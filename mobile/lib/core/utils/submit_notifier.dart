import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../network/api_exception.dart';

/// Base for one form submission (log in, register, verify...): the state is
/// idle `AsyncData(null)`, `AsyncLoading`, `AsyncData(result)` or
/// `AsyncError(ApiException)`. Screens only read the state and call methods;
/// the work happens in subclasses.
abstract class SubmitNotifier<T> extends Notifier<AsyncValue<T?>> {
  @override
  AsyncValue<T?> build() => const AsyncData(null);

  bool get isSubmitting => state.isLoading;

  /// The current error as an [ApiException], if any.
  ApiException? get error {
    final err = state.error;
    return err is ApiException ? err : null;
  }

  /// Runs [action]; returns its result, or null when it failed (see [state]).
  Future<T?> run(Future<T> Function() action) async {
    if (state.isLoading) return null; // ignore double taps
    state = const AsyncLoading();
    try {
      final result = await action();
      if (ref.mounted) state = AsyncData(result);
      return result;
    } on ApiException catch (error, stack) {
      if (ref.mounted) state = AsyncError(error, stack);
      return null;
    } catch (error, stack) {
      // A bug, not a server answer: report it (loud in debug builds) and
      // show the user a generic message instead of crashing the form.
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (ref.mounted) {
        state = AsyncError(
          const ApiException(
            kind: ApiErrorKind.unknown,
            code: 'UNKNOWN',
            message: S.unknownError,
          ),
          stack,
        );
      }
      return null;
    }
  }

  void reset() => state = const AsyncData(null);
}
