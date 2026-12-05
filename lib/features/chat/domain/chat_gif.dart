import '../../../core/config/supabase_config.dart';

/// Giphy and our own public `pet-stickers` Storage bucket are the only
/// direct-URL media sources the app renders: messages store a plain URL, and
/// accepting arbitrary hosts would let any member point a bubble at a tracker
/// or an oversized asset.
bool isAllowedGifUrl(String? value) {
  if (value == null) return false;
  final uri = Uri.tryParse(value.trim());
  if (uri == null || uri.scheme != 'https' || uri.path.length <= 1) {
    return false;
  }
  final host = uri.host.toLowerCase();
  if (host == 'giphy.com' || host.endsWith('.giphy.com')) {
    return true;
  }
  final supabaseHost = Uri.tryParse(SupabaseConfig.url)?.host.toLowerCase();
  final isProjectHost =
      (supabaseHost != null && host == supabaseHost) ||
      host == 'ijqweyrwyfmtkfsscarg.supabase.co';
  return isProjectHost &&
      uri.path.startsWith('/storage/v1/object/public/pet-stickers/');
}
