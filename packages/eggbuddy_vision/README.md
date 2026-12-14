# eggbuddy_vision

Local plugin used by EggBuddy. Runs Google MediaPipe Tasks on the phone:

| Model | Points | File (app assets) |
| --- | --- | --- |
| Pose Landmarker (full) | 33 body points | `assets/models/pose_landmarker_full.task` |
| Hand Landmarker | 21 points per hand, up to 2 hands | `assets/models/hand_landmarker.task` |
| Face Landmarker | 478 face points + 52 blendshapes | `assets/models/face_landmarker.task` |

MediaPipe version: 0.10.21 (iOS pod `MediaPipeTasksVision`, Android `com.google.mediapipe:tasks-vision`).

Frames: iOS BGRA camera frames, Android NV21 camera frames, or JPEG (ESP32-CAM).
All landmarks come back normalised (0..1) to the upright image, so no width/height
or rotation maths is needed in Dart.

Channel `eggbuddy/vision`: `init`, `detect`, `close`. See `lib/eggbuddy_vision.dart`.
