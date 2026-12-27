import 'package:harrier_core/harrier_core.dart';

/// What was read from one posting: its [stack], or the [error] that stopped it.
final class StackReading {
  const StackReading(this.hash, List<String> this.stack) : error = null;
  const StackReading.failed(this.hash, String this.error) : stack = null;

  /// The hash of the opportunity it is about.
  final String hash;

  /// The technologies the job asks for, most important first.
  final List<String>? stack;

  final String? error;
}

/// Reads which technologies each posting asks for.
abstract interface class StackReader {
  /// Reads every posting, giving each result as soon as it is ready.
  ///
  /// A posting that cannot be read gives a [StackReading.failed]. The stream
  /// ends with a [StackReaderException] when the reader itself stops working.
  Stream<StackReading> read(Iterable<Opportunity> opportunities);
}

/// The reader could not start, or stopped before the end.
final class StackReaderException implements Exception {
  StackReaderException(this.message);

  final String message;

  @override
  String toString() => message;
}
