# Uncomment the next line to define a global platform for your project
platform :ios, '15.0'

target 'LanguageOne' do
  # Comment the next line if you don't want to use dynamic frameworks
  use_frameworks!
  pod 'Firebase/Auth'
  pod 'Firebase/Firestore'
  pod 'FirebaseFirestoreSwift'
  pod 'TinderSwipeView', '~> 1.1.8'
  pod 'GoogleWebRTC'
  pod 'MaterialComponents/BottomAppBar'

  # Pods for LanguageOne

  target 'LanguageOneTests' do
    inherit! :search_paths
    # Pods for testing
  end

end

# Xcode 27 requires iOS 15+; raise every pod target's minimum so the build validates.
post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
      # gRPC-Core 1.62 trips a newer-clang error (-Wmissing-template-arg-list-after-template-kw).
      config.build_settings['OTHER_CPLUSPLUSFLAGS'] = ['$(inherited)', '-Wno-missing-template-arg-list-after-template-kw']
    end
  end

  # BoringSSL-GRPC (gRPC-Core 1.62) ships a malformed per-file flag "-GCC_WARN_INHIBIT_ALL_WARNINGS"
  # that new clang rejects. "-w" already in the same string covers it, so drop the bogus token.
  installer.pods_project.targets.each do |target|
    next unless target.name.start_with?('BoringSSL-GRPC')
    target.source_build_phase.files.each do |file|
      flags = file.settings && file.settings['COMPILER_FLAGS']
      file.settings['COMPILER_FLAGS'] = flags.gsub('-GCC_WARN_INHIBIT_ALL_WARNINGS ', '') if flags
    end
  end
end
