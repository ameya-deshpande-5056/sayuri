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
# runner. It is idempotent: re-running it keeps the project valid once the
# target exists.
#
# The embed phase must sit *before* Flutter's "Thin Binary" script phase, or
# Xcode 15/16 reports "Cycle inside Runner; building could produce unreliable
# results" and the iOS build fails. That rule, and the Thin Binary Info.plist
# input it depends on, are implemented once in
# tool/check_ios_widget_phases.py; this script creates the target and then asks
# that guard to normalise the project, so the logic has no second copy.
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

# The paths below are relative to the Xcode project's source root, which is the
# platform directory inside the repository: `ios/` or `macos/`.
PLATFORM_DIR = platform

if platform == 'ios'
  project_path = 'ios/Runner.xcodeproj'
  platform_sym = :ios
  # Matches Runner's IPHONEOS_DEPLOYMENT_TARGET (15.0) and enables iOS 15+
  # SwiftUI APIs (`foregroundStyle`, hierarchical styles, `Color(uiColor:)`).
  deployment = '15.0'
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
  # The widget's SwiftUI markup uses `foregroundStyle`, the hierarchical
  # styles (`.primary`/.secondary/.tertiary/.quaternary) and
  # `Color(nsColor:)`, which AppKit only exposes to app extensions from macOS
  # 14 (12 for some of them). The extension may target a newer system than the
  # 10.15 app, exactly as the iOS extension targets 14.0 under a 13.0 app: on
  # an older macOS the widget simply is not offered.
  deployment = '14.0'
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

# Normalising the phase order and the Thin Binary inputs is delegated to the
# single implementation in tool/check_ios_widget_phases.py. Returns true when the
# guard accepted the project.
def normalise_phases(platform)
  return true if system('python3', 'tool/check_ios_widget_phases.py', platform, '--fix')

  warn 'warning: tool/check_ios_widget_phases.py could not normalise the ' \
       'project; the release workflow runs the same guard before the build'
  false
end

def build_number(platform, platform_dir)
  xcconfig_path = if platform == 'ios'
                    File.join(platform_dir, 'Flutter', 'Generated.xcconfig')
                  else
                    File.join(platform_dir, 'Flutter', 'ephemeral',
                               'Flutter-Generated.xcconfig')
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

# Returns the group for a directory relative to the Xcode project's source root.
# The group's `path` is what makes its children resolve into that directory;
# without it a child would resolve against the parent group's directory.
def project_group(project, relative_dir)
  return project.main_group if relative_dir.empty? || relative_dir == '.'

  group = project.main_group.children.find do |child|
    child.is_a?(Xcodeproj::Project::Object::PBXGroup) &&
      (child.path == relative_dir || child.name == relative_dir)
  end
  group ||= project.main_group.new_group(File.basename(relative_dir))
  group.path = relative_dir
  group.name = File.basename(relative_dir)
  group
end

# Finds a file reference by its project-relative path, creating it when needed.
# The stock project keeps file references relative to their group (`AppDelegate
# .swift`, not `Runner/AppDelegate.swift`), so the basename is matched too.
def file_reference(project, relative)
  basename = File.basename(relative)

  existing = nil
  stack = [project.main_group]
  until stack.empty?
    group = stack.pop
    group.children.each do |child|
      if child.is_a?(Xcodeproj::Project::Object::PBXFileReference) &&
         [relative, basename].include?(child.path)
        existing = child
      elsif child.is_a?(Xcodeproj::Project::Object::PBXGroup)
        stack.push(child)
      end
    end
  end
  return existing if existing

  project_group(project, File.dirname(relative)).new_file(basename)
end

# Resolve paths relative to the repository root (script is run from there).
repo_root = File.expand_path('..', __dir__)
Dir.chdir(repo_root) unless Dir.pwd == repo_root

required_files = [shared_rel, bridge_rel] + widget_rels + [info_plist, entitlements]
missing = required_files.reject do |relative|
  File.exist?(File.join(PLATFORM_DIR, relative))
end
unless missing.empty?
  abort "error: missing required files:\n  " +
        missing.map { |relative| File.join(PLATFORM_DIR, relative) }.join("\n  ")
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
  puts 'dry-run: Runner target found'
  puts "dry-run: SayuriWidget target already present? #{!existing.nil?}"
  # The phase rules are checked by the same guard the real run uses, so the
  # dry run cannot report something different from what the build will enforce.
  guard = system('python3', 'tool/check_ios_widget_phases.py', platform)
  abort 'error: the widget phase rules are not satisfied' unless guard
  puts 'dry-run: OK'
  exit 0
end

project = Xcodeproj::Project.open(project_path)
runner = project.targets.find { |t| t.name == 'Runner' }
abort 'error: Runner target not found' unless runner

# Add the bridge + shared snapshot to the Runner target if not already there.
runner_sources = runner.source_build_phase
[shared_rel, bridge_rel].each do |relative|
  reference = file_reference(project, relative)
  next if runner_sources.files.any? { |build| build.file_ref == reference }

  runner_sources.add_file_reference(reference)
end

# The target may already exist in the project (an earlier run added it and its
# pbxproj was committed). Refresh its deployment target instead of skipping it:
# the widget's SwiftUI needs a macOS 14 app extension, and a target that keeps
# the 11.0 it was first created with fails to compile.
if (existing = project.targets.find { |t| t.name == 'SayuriWidget' })
  existing.build_configurations.each do |config|
    if platform == 'ios'
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = deployment
    else
      config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = deployment
    end
  end
  project.save
  normalise_phases(platform)
  puts "SayuriWidget target already present (#{existing.uuid}); " \
       "deployment target set to #{deployment}"
  exit 0
end

extension_target = project.new_target(
  :app_extension,
  'SayuriWidget',
  platform_sym,
  deployment
)

version_name, version_number = build_number(platform, PLATFORM_DIR)
extension_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_NAME'] = 'SayuriWidget'
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = "#{APP_ID}.SayuriWidget"
  # An app extension must declare its package type, or the embedded binary
  # fails App Store validation.
  config.build_settings['PRODUCT_BUNDLE_PACKAGE_TYPE'] = 'XPC!'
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
  reference = file_reference(project, relative)
  next if ext_sources.files.any? { |build| build.file_ref == reference }

  ext_sources.add_file_reference(reference)
end

# Embed the extension into the Runner app.
embed_phase = runner.new_copy_files_build_phase('Embed Foundation Extensions')
embed_phase.symbol_dst_subfolder_spec = :plug_ins
build_file = embed_phase.add_file_reference(extension_target.product_reference)
build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
runner.add_dependency(extension_target)

# Make sure the Runner target declares the App Group entitlement.
runner_has_entitlements = runner.build_configurations.any? do |config|
  config.build_settings['CODE_SIGN_ENTITLEMENTS']
end
unless runner_has_entitlements
  runner.build_configurations.each do |config|
    config.build_settings['CODE_SIGN_ENTITLEMENTS'] = runner_entitlements
  end
end

project.save
normalise_phases(platform)
puts "Added SayuriWidget target to #{project_path}"
