#
# EggBuddy's local plugin: on-device MediaPipe pose, hand and face landmarks.
# MediaPipe for iOS ships only as a CocoaPod, so this plugin uses CocoaPods
# (no Package.swift).
#
Pod::Spec.new do |s|
  s.name             = 'eggbuddy_vision'
  s.version          = '0.1.0'
  s.summary          = 'MediaPipe pose, hand and face landmarks for EggBuddy.'
  s.description      = 'Runs MediaPipe Tasks (pose, hands, face) on camera frames and JPEGs.'
  s.homepage         = 'https://github.com/user7468-available/eggbuddy'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'EggBuddy' => 'noreply@github.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'eggbuddy_vision/Sources/eggbuddy_vision/**/*.swift'
  s.resource_bundles = { 'eggbuddy_vision_privacy' => ['eggbuddy_vision/Sources/eggbuddy_vision/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  # Keep in step with android/build.gradle.kts (com.google.mediapipe:tasks-vision).
  s.dependency 'MediaPipeTasksVision', '0.10.21'
  s.platform         = :ios, '15.0'
  # MediaPipe's frameworks are static; this pod must be built static too.
  s.static_framework = true
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
end
