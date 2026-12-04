#!/usr/bin/env ruby
# frozen_string_literal: true

# Adds the Sayuri WidgetKit extension to the iOS or macOS Xcode project.
#
# Usage:
#   ruby tool/configure_widget_targets.rb ios|macos [--dry-run]
#
# WidgetKit extensions need their own app-extension target plus an embed phase
# in the Runner target. Hand-editing the openstep pbxproj for that is fragile,
# so this script uses the xcodeproj gem, which is installed on every macOS CI
# runner. It is idempotent: re-running it is a no-op once the target exists.
#
# --dry-run validates inputs and project structure without writing anything; CI
# runs it first so a malformed setup fails before the real build.

require 'optparse'

options = { dry_run: false }
OptionParser.new do |parser|
  parser.banner = 'Usage: configure_widget_targets.rb ios|macos [--dry-run]'
  parser.on('--dry-run', 'Validate without modifying the project') do
    options[:dry_run] = true
  end
end.parse!

platform = ARGV.shift
unless %w[ios macos].include?(platform)
  abort "error: platform must be 'ios' or 'macos' (got #{platform.inspect})"
end

begin
  require 'xcodeproj'
rescue LoadError
  abort "error: the 'xcodeproj' gem is required (gem install xcodeproj)"
end

APP_GROUP = 'group.com.sayuri.sayuri'
APP_ID = 'com.sayuri.sayuri'

def build_number(project_dir)
  xcconfig_path = if platform == 'ios'
                    File.join(project_dir, 'Flutter', 'Generated.xcconfig')
                  else
                    File.join(project_dir, 'Flutter', 'ephemeral', 'Flutter-Generated.xcconfig')
                  end
  name = '1.0'
  number = '1'
  if File.exist?(xcconfig_path)
    File.foreach(xcconfig_path) do |line|
      if line =~ /FLUTTER_BUILD_NAME=(.+)/
        name = Regexp.last_match(1).strip
      elsif line =~ /FLUTTER_BUILD_NUMBER=(.+)/
        number = Regexp.last_match(1).strip
      end
    end
  end
  [name, number]
end

if platform == 'ios'
  project_path = 'ios/Runner.xcodeproj'
  platform_sym = :ios
  deployment = '14.0'
  shared_rel = 'Shared/NowPlayingSnapshot.swift'
  bridge_rel = 'Runner/NowPlayingWidgetBridge.swift'
  widget_rels = %w[
    SayuriWidget/SayuriWidget.swift
    SayuriWidget/SayuriWidgetBundle.swift
  ]
  info_plist = 'SayuriWidget/Info.plist'
  entitlements = 'SayuriWidget/SayuriWidget.entitlements'
  runner_entitlements = 'Runner/Runner.entitlements'
else
  project_path = 'macos/Runner.xcodeproj'
  platform_sym = :osx
  deployment = '11.0'
  shared_rel = 'Shared/NowPlayingSnapshot.swift'
  bridge_rel = 'Runner/NowPlayingBridge.swift'
  widget_rels = %w[
    SayuriWidget/SayuriWidget.swift
    SayuriWidget/SayuriWidgetBundle.swift
  ]
  info_plist = 'SayuriWidget/Info.plist'
  entitlements = 'SayuriWidget/SayuriWidget.entitlements'
  runner_entitlements = 'Runner/Release.entitlements'
end

# Resolve paths relative to the repository root (script is run from there).
repo_root = File.expand_path('..', __dir__)
Dir.chdir(repo_root) unless Dir.pwd == repo_root

required_files = [shared_rel, bridge_rel] + widget_rels + [info_plist, entitlements]
missing = required_files.reject { |p| File.exist?(p) }
unless missing.empty?
  abort "error: missing required files:\n  #{missing.join("\n  ")}"
end
unless File.exist?(project_path)
  abort "error: Xcode project not found: #{project_path}"
end

# Dry-run: validate structure without touching the project.
if options[:dry_run]
  puts "dry-run: platform=#{platform}"
  puts "dry-run: project=#{project_path}"
  puts "dry-run: deployment target=#{deployment}"
  puts "dry-run: required files OK (#{required_files.size})"
  # Open read-only to confirm the project parses and the Runner target exists.
  begin
    project = Xcodeproj::Project.open(project_path)
  rescue StandardError => e
    abort "error: could not open project: #{e.class}: #{e.message}"
  end
  runner = project.targets.find { |t| t.name == 'Runner' }
  abort 'error: Runner target not found' unless runner
  existing = project.targets.find { |t| t.name == 'SayuriWidget' }
  puts "dry-run: Runner target found"
  puts "dry-run: SayuriWidget target already present? #{!existing.nil?}"
  puts 'dry-run: OK'
  exit 0
end

project = Xcodeproj::Project.open(project_path)
runner = project.targets.find { |t| t.name == 'Runner' }
abort 'error: Runner target not found' unless runner

# Add the bridge + shared snapshot to the Runner target if not already there.
runner_sources = runner.source_build_phase
[shared_rel, bridge_rel].each do |relative|
  basename = File.basename(relative)
  next if runner_sources.files.any? { |f| f.file_ref&.path == basename }

  # Find or create the file reference.
  file_ref = nil
  find_file = lambda do |group|
    group.children.each do |child|
      if child.is_a?(Xcodeproj::Project::Object::PBXFileReference) && child.path == relative
        file_ref = child
      elsif child.is_a?(Xcodeproj::Project::Object::PBXGroup)
        find_file.call(child)
      end
    end
  end
  find_file.call(project.main_group)
  file_ref ||= project.main_group.new_file(relative)
  runner_sources.add_file_reference(file_ref)
end

# Idempotency: nothing to do if the extension target already exists.
if (existing = project.targets.find { |t| t.name == 'SayuriWidget' })
  project.save
  puts "SayuriWidget target already present (#{existing.uuid})"
  exit 0
end

extension_target = project.new_target(
  :app_extension,
  'SayuriWidget',
  platform_sym,
  deployment
)

version_name, version_number = build_number(platform == 'ios' ? 'ios' : 'macos')
extension_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = "#{APP_ID}.SayuriWidget"
  config.build_settings['INFOPLIST_FILE'] = info_plist
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = entitlements
  config.build_settings['SWIFT_VERSION'] = '5.0'
  config.build_settings['SKIP_INSTALL'] = 'YES'
  config.build_settings['MARKETING_VERSION'] = version_name
  config.build_settings['CURRENT_PROJECT_VERSION'] = version_number
  config.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
  if platform == 'ios'
    config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = deployment
    config.build_settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  else
    config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = deployment
    config.build_settings['LD_RUNPATH_SEARCH_PATHS'] = [
      '@executable_path/../Frameworks',
      '@executable_path/../../../../Frameworks'
    ]
  end
end

# Add widget sources + shared snapshot to the extension target.
ext_sources = extension_target.source_build_phase
(widget_rels + [shared_rel]).each do |relative|
  basename = File.basename(relative)
  next if ext_sources.files.any? { |f| f.file_ref&.path == basename }

  file_ref = nil
  find_file = lambda do |group|
    group.children.each do |child|
      if child.is_a?(Xcodeproj::Project::Object::PBXFileReference) && child.path == relative
        file_ref = child
      elsif child.is_a?(Xcodeproj::Project::Object::PBXGroup)
        find_file.call(child)
      end
    end
  end
  find_file.call(project.main_group)
  file_ref ||= project.main_group.new_file(relative)
  ext_sources.add_file_reference(file_ref)
end

# Embed the extension into the Runner app.
embed_phase = runner.new_copy_files_build_phase('Embed Foundation Extensions')
embed_phase.symbol_dst_subfolder_spec = :plug_ins
build_file = embed_phase.add_file_reference(extension_target.product_reference)
build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
runner.add_dependency(extension_target)

# Make sure the Runner target declares the App Group entitlement.
unless runner.build_configurations.any? { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] }
  runner.build_configurations.each do |config|
    config.build_settings['CODE_SIGN_ENTITLEMENTS'] = runner_entitlements
  end
end

project.save
puts "Added SayuriWidget target to #{project_path}"
