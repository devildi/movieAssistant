import argparse
import json
import time
import sys
import os
import warnings

# Suppress warnings (e.g. imp module deprecation)
warnings.filterwarnings("ignore")

# Function to load the Resolve API module
def load_resolve_api():
    import imp
    ext = ".so"
    if sys.platform.startswith("darwin"):
        path = "/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Libraries/Fusion/fusionscript" + ext
    elif sys.platform.startswith("win") or sys.platform.startswith("cygwin"):
        path = os.getenv("PROGRAMFILES") + "\\Blackmagic Design\\DaVinci Resolve\\fusionscript" + ext
    elif sys.platform.startswith("linux"):
        path = "/opt/resolve/libs/Fusion/fusionscript" + ext
    
    try:
        script_module = imp.load_dynamic("fusionscript", path)
        resolve = script_module.scriptapp("Resolve")
        if resolve:
            return resolve
    except ImportError:
        pass
    return None

def main():
    parser = argparse.ArgumentParser(description="Export timeline clips metadata and frames.")
    parser.add_argument("--output-dir", help="Directory to save exported frames", required=False)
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
    
    # Get items from the first video track (track index 1)
    track_type = "video"
    track_index = 1
    items = timeline.GetItemListInTrack(track_type, track_index)
    
    if not items:
        print(json.dumps([])) # Return empty list
        return

    # Get Timeline Start Frame (often 01:00:00:00 i.e. 86400 or 90000)
    timeline_start_frame = timeline.GetStartFrame()
    
    # Get Frame Rate from project settings or timeline
    # Typically GetSetting("timelineFrameRate") or similar. 
    # For script robustness, let's try to infer or fallback.
    fps = project.GetSetting("timelineFrameRate")
    if fps:
        # returns string like "24.000", convert to float/int
        try:
           fps = float(fps)
        except:
           fps = 24.0
    else:
        fps = 24.0 

    # Helper to convert frames to timecode
    def frames_to_timecode(frames, fps):
        # Handle drop frame if necessary (complex), but standard method:
        # This is a simplified calculation assuming non-drop frame for now.
        total_seconds = int(frames / fps)
        remainder_frames = int(frames % fps)
        
        hours = int(total_seconds / 3600)
        minutes = int((total_seconds % 3600) / 60)
        seconds = int(total_seconds % 60)
        
        return f"{hours:02d}:{minutes:02d}:{seconds:02d}:{remainder_frames:02d}"

    output_dir = args.output_dir
    results = []
    
    # Ensure output directory exists if specified
    if output_dir and not os.path.exists(output_dir):
        try:
            os.makedirs(output_dir)
        except OSError as e:
            print(json.dumps({"error": f"Failed to create output directory: {e}"}))
            sys.exit(1)

    for item in items:
        name = item.GetName()
        start_frame_absolute = item.GetStart()
        end_frame_absolute = item.GetEnd()
        
        # Calculate duration from Start and End points on the timeline
        # This is often more reliable than GetDuration for retimed clips
        duration = end_frame_absolute - start_frame_absolute
        
        # Calculate relative start frame (0-based)
        start_frame_relative = start_frame_absolute - timeline_start_frame
        
        image_path = ""
        
        if output_dir:
            # Move Playhead to start of clip (using absolute frame converted to TC)
            tc = frames_to_timecode(start_frame_absolute, fps)
            timeline.SetCurrentTimecode(tc)
            
            # small delay to ensure playhead moves
            # time.sleep(0.05) 
            
            # Export Frame
            safe_name = "".join([c for c in name if c.isalnum() or c in (' ', '-', '_')]).rstrip()
            filename = f"{safe_name}_{int(start_frame_relative)}.jpg"
            full_path = os.path.join(output_dir, filename)
            
            # Try ExportCurrentFrameAsStill (available in newer versions)
            # If not available, we might skip image or try grabStill (more complex)
            # For simplicity in this demo, we assume relatively modern Resolve
            try:
                # API usually expects forward slashes or platform specific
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
        
    print(json.dumps(results, indent=2))

if __name__ == "__main__":
    main()
