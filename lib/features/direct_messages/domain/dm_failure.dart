/// Failures that can occur in direct messaging operations.
class DmFailure implements Exception {
  const DmFailure(this.message);
  
  final String message;

  @override
  String toString() => 'DmFailure: $message';
}
