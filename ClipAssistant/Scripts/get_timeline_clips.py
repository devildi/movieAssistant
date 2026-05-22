import argparse
import json
import sys
import os
import importlib.util

def load_resolve_api():
    ext = ".so"
    if sys.platform.startswith("darwin"):
        path = "/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Libraries/Fusion/fusionscript" + ext
    elif sys.platform.startswith("win") or sys.platform.startswith("cygwin"):
        path = os.getenv("PROGRAMFILES", "") + "\\Blackmagic Design\\DaVinci Resolve\\fusionscript.dll"
    elif sys.platform.startswith("linux"):
        path = "/opt/resolve/libs/Fusion/fusionscript" + ext
    else:
        return None

    try:
        spec = importlib.util.spec_from_file_location("fusionscript", path)
        if spec is None or spec.loader is None:
            return None
        script_module = importlib.util.module_from_spec(spec)
        sys.modules["fusionscript"] = script_module
        spec.loader.exec_module(script_module)
        resolve = script_module.scriptapp("Resolve")
        if resolve:
            return resolve
    except Exception:
        pass
    return None

def report_progress(current, total):
    msg = "PROGRESS:%d/%d\n" % (current, total)
    sys.stderr.write(msg)
    sys.stderr.flush()

def main():
    parser = argparse.ArgumentParser(description="Export timeline clips metadata and frames.")
    parser.add_argument("--output-dir", help="Directory to save exported frames", required=False)
    parser.add_argument("--no-images", action="store_true", help="Skip exporting still frames (metadata only)")
    parser.add_argument("--max-items", type=int, default=0, help="Limit number of items to export (0 = all)")
    args = parser.parse_args()

    resolve = load_resolve_api()
    if not resolve:
        print(json.dumps({"error": "Could not connect to DaVinci Resolve API."}))
        sys.exit(1)

    project_manager = resolve.GetProjectManager()
    project = project_manager.GetCurrentProject()
    if not project:
        print(json.dumps({"error": "No project is currently open."}))
        sys.exit(1)

    timeline = project.GetCurrentTimeline()
    if not timeline:
        print(json.dumps({"error": "No timeline is currently active."}))
        sys.exit(1)

    track_type = "video"
    track_index = 1
    items = timeline.GetItemListInTrack(track_type, track_index)

    if not items:
        print(json.dumps([]))
        return

    if args.max_items > 0:
        items = items[:args.max_items]

    total = len(items)
    report_progress(0, total)

    timeline_start_frame = timeline.GetStartFrame()

    fps = project.GetSetting("timelineFrameRate")
    if fps:
        try:
           fps = float(fps)
        except:
           fps = 24.0
    else:
        fps = 24.0

    def frames_to_timecode(frames, fps):
        total_seconds = int(frames / fps)
        remainder_frames = int(frames % fps)
        hours = int(total_seconds / 3600)
        minutes = int((total_seconds % 3600) / 60)
        seconds = int(total_seconds % 60)
        return f"{hours:02d}:{minutes:02d}:{seconds:02d}:{remainder_frames:02d}"

    output_dir = args.output_dir
    if output_dir and not os.path.exists(output_dir) and not args.no_images:
        try:
            os.makedirs(output_dir)
        except OSError as e:
            print(json.dumps({"error": f"Failed to create output directory: {e}"}))
            sys.exit(1)

    results = []
    export_images = bool(output_dir) and not args.no_images

    for idx, item in enumerate(items):
        name = item.GetName()
        start_frame_absolute = item.GetStart()
        end_frame_absolute = item.GetEnd()
        duration = end_frame_absolute - start_frame_absolute
        start_frame_relative = start_frame_absolute - timeline_start_frame

        image_path = ""

        if export_images:
            tc = frames_to_timecode(start_frame_absolute, fps)
            timeline.SetCurrentTimecode(tc)

            safe_name = "".join([c for c in name if c.isalnum() or c in (' ', '-', '_')]).rstrip()
            filename = f"{safe_name}_{int(start_frame_relative)}.jpg"
            full_path = os.path.join(output_dir, filename)

            try:
                if project.ExportCurrentFrameAsStill(full_path):
                     image_path = full_path
            except Exception:
                pass

        results.append({
            "name": name,
            "duration": duration,
            "startFrame": start_frame_relative,
            "imagePath": image_path
        })

        report_progress(idx + 1, total)

    print(json.dumps(results, indent=2))

if __name__ == "__main__":
    main()
