#!/usr/bin/env ruby
require 'xcodeproj'
require 'fileutils'

root = File.expand_path('..', __dir__)
ios = File.join(root, 'ios')
project_path = File.join(ios, 'ComboFlow.xcodeproj')
# Preserve the checked-in Swift package lock and Xcode workspace settings.
project = Xcodeproj::Project.new(project_path)
project.root_object.attributes['LastUpgradeCheck'] = '2700'
app = project.new_target(:application, 'ComboFlow', :ios, '17.0')
[
  ['WebRTC', 'stasel/WebRTC', '159.0.0'],
  ['GoogleMobileAds', 'googleads/swift-package-manager-google-mobile-ads', '13.13.0']
].each do |name, repo, version|
  package = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
  package.repositoryURL = "https://github.com/#{repo}.git"
  package.requirement = { 'kind' => 'exactVersion', 'version' => version }
  project.root_object.package_references << package
  product = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  product.package = package
  product.product_name = name
  app.package_product_dependencies << product
  framework = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  framework.product_ref = product
  app.frameworks_build_phase.files << framework
end
tests = project.new_target(:unit_test_bundle, 'ComboFlowTests', :ios, '17.0')
tests.add_dependency(app)
ui_tests = project.new_target(:ui_test_bundle, 'ComboFlowUITests', :ios, '17.0')
ui_tests.add_dependency(app)
config = project.main_group.new_file('Config.xcconfig')
storekit_ref = project.main_group.new_file('ComboFlow.storekit')
tests.resources_build_phase.add_file_reference(storekit_ref)
app_group = project.main_group.new_group('ComboFlow', 'ComboFlow')
Dir.glob(File.join(ios, 'ComboFlow', '**', '*.swift')).sort.each do |path|
  ref = app_group.new_file(path.delete_prefix(File.join(ios, 'ComboFlow') + '/'))
  app.source_build_phase.add_file_reference(ref)
end
resources = app_group.new_group('Resources', 'Resources')
%w[Assets.xcassets Media Legal].each do |name|
  next unless File.exist?(File.join(ios, 'ComboFlow', 'Resources', name))
  ref = resources.new_file(name)
  ref.last_known_file_type = name.end_with?('xcassets') ? 'folder.assetcatalog' : 'folder'
  app.resources_build_phase.add_file_reference(ref)
end
privacy = resources.new_file('PrivacyInfo.xcprivacy')
app.resources_build_phase.add_file_reference(privacy)
[['ComboFlowTests', tests], ['ComboFlowUITests', ui_tests]].each do |name, target|
  group = project.main_group.new_group(name, name)
  Dir.glob(File.join(ios, name, '**', '*.swift')).sort.each do |path|
    target.source_build_phase.add_file_reference(group.new_file(path.delete_prefix(File.join(ios, name) + '/')))
  end
end
project.build_configurations.each do |c|
  c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  c.build_settings['SWIFT_VERSION'] = '5.0'
end
app.build_configurations.each do |c|
  c.base_configuration_reference = config
  c.build_settings.merge!({
    'INFOPLIST_FILE' => 'ComboFlow/Info.plist',
    'CODE_SIGN_ENTITLEMENTS' => 'ComboFlow/ComboFlow.entitlements',
    'CODE_SIGN_STYLE' => 'Automatic',
    'TARGETED_DEVICE_FAMILY' => '1',
    'MARKETING_VERSION' => '1.0', 'CURRENT_PROJECT_VERSION' => '1',
    'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon',
    'SWIFT_EMIT_LOC_STRINGS' => 'YES',
    'SWIFT_STRICT_CONCURRENCY' => 'targeted',
    'ENABLE_USER_SCRIPT_SANDBOXING' => 'YES'
  })
end
[tests, ui_tests].each do |target|
  target.build_configurations.each do |c|
    c.build_settings['GENERATE_INFOPLIST_FILE'] = 'YES'
    c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = "com.comboflow.#{target.name.downcase}"
    c.build_settings['TARGETED_DEVICE_FAMILY'] = '1'
    if target == tests
      c.build_settings['TEST_HOST'] = '$(BUILT_PRODUCTS_DIR)/ComboFlow.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/ComboFlow'
      c.build_settings['BUNDLE_LOADER'] = '$(TEST_HOST)'
    else
      c.build_settings['TEST_TARGET_NAME'] = 'ComboFlow'
    end
  end
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_test_target(tests)
scheme.add_test_target(ui_tests)
scheme.set_launch_target(app)
scheme.save_as(project_path, 'ComboFlow', true)
local_scheme = Xcodeproj::XCScheme.new
local_scheme.add_build_target(app)
local_scheme.add_test_target(tests)
local_scheme.set_launch_target(app)
local_scheme.launch_action.xml_element.add_element('StoreKitConfigurationFileReference', { 'identifier' => '../../ComboFlow.storekit' })
local_scheme.save_as(project_path, 'ComboFlow-StoreKit', true)
puts "Generated #{project_path}"
