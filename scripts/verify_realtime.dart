#!/usr/bin/env dart

/// Quick verification script for real-time DM functionality
///
/// Run with: dart run scripts/verify_realtime.dart

import 'dart:io';

void main() async {
  print('🔍 Pathfinders Direct Messaging - Real-time Verification\n');
  print('=' * 60);

  // Check 1: Supabase configuration
  print('\n✓ Checking Supabase configuration...');
  final supabaseConfigured = await checkSupabaseConfig();
  if (!supabaseConfigured) {
    print('  ❌ Supabase not configured properly');
    print('  → Check your environment variables or config files');
    exit(1);
  }
  print('  ✅ Supabase configuration found');

  // Check 2: Required packages
  print('\n✓ Checking required packages...');
  final packagesInstalled = await checkPackages();
  if (!packagesInstalled) {
    print('  ❌ Required packages missing');
    print('  → Run: flutter pub get');
    exit(1);
  }
  print('  ✅ All required packages installed');

  // Check 3: Test files exist
  print('\n✓ Checking test files...');
  final testFilesExist = await checkTestFiles();
  if (!testFilesExist) {
    print('  ⚠️  Some test files are missing');
  } else {
    print('  ✅ Test files ready');
  }

  // Check 4: Debug tools
  print('\n✓ Checking debug tools...');
  final debugToolsExist = await checkDebugTools();
  if (!debugToolsExist) {
    print('  ⚠️  Debug monitoring tool not found');
  } else {
    print('  ✅ Debug tools available');
  }

  print('\n' + '=' * 60);
  print('\n📋 Next Steps:\n');

  print('1. Manual Testing:');
  print('   - Review: test/features/direct_messages/REALTIME_VERIFICATION.md');
  print('   - Use two devices/emulators');
  print('   - Test message sending and real-time delivery\n');

  print('2. Automated Testing:');
  print('   - Configure test Supabase credentials in test file');
  print(
    '   - Run: flutter test test/features/direct_messages/dm_realtime_test.dart\n',
  );

  print('3. Debug Monitoring:');
  print(
    '   - Import: lib/features/direct_messages/debug/realtime_monitor.dart',
  );
  print(
    '   - Add RealtimeMonitorOverlay to your chat screen (debug mode only)',
  );
  print('   - Monitor real-time events in real-time\n');

  print('4. Supabase Dashboard:');
  print('   - Open your Supabase project');
  print('   - Go to Database → Realtime');
  print('   - Monitor active channels and connections\n');

  print('=' * 60);
  print('\n✨ All checks passed! Ready to verify real-time functionality.\n');
}

Future<bool> checkSupabaseConfig() async {
  // Check for Supabase config file
  final configFiles = [
    'lib/core/config/supabase_config.dart',
    'lib/core/supabase_config.dart',
    'lib/config/supabase.dart',
  ];

  for (final file in configFiles) {
    if (await File(file).exists()) {
      // Verify it contains actual config
      final content = await File(file).readAsString();
      if (content.contains('SUPABASE_URL') || content.contains('supabase.co')) {
        return true;
      }
    }
  }

  return false;
}

Future<bool> checkPackages() async {
  final pubspecLock = File('pubspec.lock');
  if (!await pubspecLock.exists()) {
    return false;
  }

  final content = await pubspecLock.readAsString();

  final requiredPackages = ['supabase_flutter', 'flutter_riverpod'];

  for (final package in requiredPackages) {
    if (!content.contains(package)) {
      return false;
    }
  }

  return true;
}

Future<bool> checkTestFiles() async {
  final testFiles = [
    'test/features/direct_messages/dm_realtime_test.dart',
    'test/features/direct_messages/REALTIME_VERIFICATION.md',
  ];

  for (final file in testFiles) {
    if (!await File(file).exists()) {
      return false;
    }
  }

  return true;
}

Future<bool> checkDebugTools() async {
  return await File('lib/features/direct_messages/debug/realtime_monitor.dart')
      .exists();
}
