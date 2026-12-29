# Makes a project that holds nothing but the tour, so the app's own stays as it is.
# Usage: project.rb <folder of Tour.swift> <new project>
require 'xcodeproj'
project = Xcodeproj::Project.new(ARGV[1])
target = project.new_target(:ui_test_bundle, 'Tour', :ios, '16.4', nil, :swift)
target.add_file_references([project.new_file(File.expand_path('Tour.swift', ARGV[0]))])
target.build_configurations.each do |c|
  c.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'io.github.johannwzk.skitogether.tour',
    'GENERATE_INFOPLIST_FILE' => 'YES', 'SWIFT_VERSION' => '5.0', 'CODE_SIGNING_ALLOWED' => 'YES',
    'CODE_SIGN_IDENTITY' => '-', 'TARGETED_DEVICE_FAMILY' => '1'
  )
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.add_test_target(target)
scheme.save_as(ARGV[1], 'Tour')
