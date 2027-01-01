# Regenerates PhotoBorder.xcodeproj from the files on disk.
# Usage: gem install xcodeproj && ruby scripts/generate_project.rb
require 'fileutils'
require 'xcodeproj'

root = File.expand_path('..', __dir__)
path = File.join(root, 'PhotoBorder.xcodeproj')
FileUtils.rm_rf(path)
project = Xcodeproj::Project.new(path)
app = project.new_target(:application, 'PhotoBorder', :ios, '17.0', nil, :swift)

group = project.main_group.new_group('PhotoBorder', 'PhotoBorder')
%w[App Core Views].each do |name|
  folder = group.new_group(name, name)
  Dir[File.join(root, 'PhotoBorder', name, '*.swift')].sort.each do |file|
    app.add_file_references([folder.new_file(File.basename(file))])
  end
end
app.add_resources([group.new_file('Assets.xcassets'), group.new_file('PrivacyInfo.xcprivacy')])

app.build_configurations.each do |config|
  config.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'com.example.photoborder',
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'MARKETING_VERSION' => '1.0',
    'CURRENT_PROJECT_VERSION' => '1',
    'SWIFT_VERSION' => '5.0',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'CODE_SIGN_STYLE' => 'Automatic',
    'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon',
    'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => 'AccentColor',
    'GENERATE_INFOPLIST_FILE' => 'YES',
    'INFOPLIST_KEY_ITSAppUsesNonExemptEncryption' => 'NO',
    'INFOPLIST_KEY_LSApplicationCategoryType' => 'public.app-category.photography',
    'INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription' => 'PhotoBorder saves your finished photos to your library.',
    'INFOPLIST_KEY_UIApplicationSceneManifest_Generation' => 'YES',
    'INFOPLIST_KEY_UILaunchScreen_Generation' => 'YES',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone' => 'UIInterfaceOrientationPortrait',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad' =>
      'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown ' \
      'UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight'
  )
end

tests_group = project.main_group.new_group('Tests', 'Tests')
add_tests = lambda do |name, type, folders, settings|
  target = project.new_target(type, name, :ios, '17.0', nil, :swift)
  target.add_dependency(app)
  folders.each do |folder_name|
    folder = tests_group.new_group(folder_name, folder_name)
    Dir[File.join(root, 'Tests', folder_name, '*.swift')].sort.each do |file|
      target.add_file_references([folder.new_file(File.basename(file))])
    end
  end
  target.build_configurations.each do |config|
    config.build_settings.merge!(
      'PRODUCT_BUNDLE_IDENTIFIER' => "com.example.photoborder.#{name}",
      'PRODUCT_NAME' => '$(TARGET_NAME)',
      'SWIFT_VERSION' => '5.0',
      'CODE_SIGN_STYLE' => 'Automatic',
      'GENERATE_INFOPLIST_FILE' => 'YES',
      **settings
    )
  end
  target
end
unit_tests = add_tests.call('PhotoBorderTests', :unit_test_bundle, %w[BorderCoreTests ExportTests],
                            'TEST_HOST' => '$(BUILT_PRODUCTS_DIR)/PhotoBorder.app/PhotoBorder',
                            'BUNDLE_LOADER' => '$(TEST_HOST)')
screen_tests = add_tests.call('PhotoBorderUITests', :ui_test_bundle, %w[ScreenTests],
                              'TEST_TARGET_NAME' => 'PhotoBorder')
app.build_configurations.each do |config|
  config.build_settings['ENABLE_TESTABILITY'] = 'YES' if config.name == 'Debug'
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, unit_tests, launch_target: true)
scheme.add_test_target(screen_tests)
scheme.save_as(path, 'PhotoBorder', true)
