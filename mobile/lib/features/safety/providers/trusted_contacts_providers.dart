import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/submit_notifier.dart';
import '../data/models/trusted_contact.dart';
import '../data/repository/trusted_contacts_repository.dart';

/// The user's trusted contacts (managed in Settings, suggested when
/// sharing a plan).
final trustedContactsProvider =
    FutureProvider.autoDispose<List<TrustedContact>>(
      (ref) => ref.watch(trustedContactsRepositoryProvider).list(),
    );

/// Adds and removes contacts; the list reloads after each change.
class TrustedContactsEditor extends SubmitNotifier<TrustedContact> {
  TrustedContactsRepository get _repo =>
      ref.read(trustedContactsRepositoryProvider);

  Future<TrustedContact?> add({
    required String name,
    String? phone,
    String? email,
  }) => run(() async {
    final contact = await _repo.add(name: name, phone: phone, email: email);
    ref.invalidate(trustedContactsProvider);
    return contact;
  });

  /// Returns null on failure (see [error]); the removed contact otherwise.
  Future<TrustedContact?> remove(TrustedContact contact) => run(() async {
    await _repo.remove(contact.id);
    ref.invalidate(trustedContactsProvider);
    return contact;
  });
}

final trustedContactsEditorProvider =
    NotifierProvider.autoDispose<
      TrustedContactsEditor,
      AsyncValue<TrustedContact?>
    >(TrustedContactsEditor.new);
