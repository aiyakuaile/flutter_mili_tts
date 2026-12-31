#
# flutter_mili_tts macOS: downloads the prebuilt MiliTts.xcframework from this repo's GitHub Release at pod
# install time and verifies SHA256. Fails loudly on download/verify errors.
#
Pod::Spec.new do |s|
  s.name             = 'flutter_mili_tts'
  s.version          = '0.1.0'
  s.summary          = 'On-device Mandarin Chinese text-to-speech (mili-tts) (FFI).'
  s.description      = 'Prebuilt mili-tts native library for Flutter via FFI.'
  s.homepage         = 'https://github.com/aiyakuaile/flutter_mili_tts'
  s.license          = { :type => 'Apache-2.0', :file => '../LICENSE' }
  s.author           = { 'aiyakuaile' => 'aiyakuaile@users.noreply.github.com' }
  s.source           = { :path => '.' }
  s.platform         = :osx, '13.0'
  s.prepare_command  = <<-CMD
    sh ../tool/fetch_prebuilt.sh macos Frameworks
  CMD
  s.vendored_frameworks = 'Frameworks/MiliTts.xcframework'
  s.dependency 'FlutterMacOS'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
