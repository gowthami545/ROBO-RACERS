# Robo Racers – Future Drive

A 3D futuristic robotic sports car racing game built for Windows PC using **Godot 4.x** and **GDScript**, featuring procedural futuristic city architecture, multi-part robotic sports cars, arcade-realistic `VehicleBody3D` driving physics, AI racing opponents, and synthesized audio/effects.

## Controls
- **W / Up Arrow**: Accelerate
- **S / Down Arrow**: Brake / Reverse
- **A / D (or Left / Right Arrow)**: Steer Left / Right
- **Space**: Handbrake Drift
- **Shift**: Plasma Boost
- **C**: Cycle Camera Mode (Chase, Wide Action, Hood, Drone)
- **R**: Reset Car to Track
- **Esc**: Pause Menu

## Running the Project
1. Open **Godot 4.x** (tested on **Godot 4.7.2-stable**).
2. Click **Import** and select `project.godot` in this folder.
3. Press **F5** (or click **Run Project**) to launch the Main Menu.

## Exporting a Windows Executable (`.exe`)
1. In Godot Editor, open **Editor -> Manage Export Templates...** and click **Download and Install** for your Godot 4.x version (one-time setup, ~800 MB).
2. Open **Project -> Export...**.
3. Select the preconfigured **Windows Desktop** preset (from `export_presets.cfg`), which outputs a single self-contained executable (`binary_format/embed_pck=true`) to `build/RoboRacers_FutureDrive.exe`.
4. Click **Export Project...**, uncheck *Export With Debug* for a release build, and save.

### Command-Line Export (Optional)
Once export templates are installed, you can also export from PowerShell:
```powershell
mkdir build -Force
godot --headless --path . --export-release "Windows Desktop" "build/RoboRacers_FutureDrive.exe"
```
