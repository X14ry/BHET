import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/trusted_contact.dart';
import '../../providers/trusted_contacts_providers.dart';

/// Up to three people the user trusts. BHET never contacts them; they are
/// suggested when the user shares an accepted meetup plan.
class TrustedContactsScreen extends ConsumerWidget {
  const TrustedContactsScreen({super.key});

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    TrustedContact contact,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.removeContactQuestion(contact.name)),
        content: const Text(S.removeContactBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(S.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(S.remove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final editor = ref.read(trustedContactsEditorProvider.notifier);
    final removed = await editor.remove(contact);
    if (!context.mounted) return;
    final message = removed != null
        ? S.contactRemoved(contact.name)
        : editor.error?.message ?? S.unknownError;
    // The result is shown here, not as an error of the add form below.
    editor.reset();
    showAppSnackBar(context, message);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(trustedContactsProvider);
    final busy = ref.watch(trustedContactsEditorProvider).isLoading;
    return Scaffold(
      appBar: AppBar(title: const Text(S.trustedContacts)),
      body: contacts.when(
        skipLoadingOnRefresh: true,
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(trustedContactsProvider),
        ),
        data: (list) {
          final theme = Theme.of(context);
          return FormPage(
            children: [
              const Text(S.trustedContactsIntro),
              const SizedBox(height: Spacing.md),
              if (list.isEmpty)
                const StatusBanner(
                  kind: StatusKind.info,
                  message: S.noContactsYet,
                ),
              for (final contact in list)
                Card(
                  margin: const EdgeInsets.only(bottom: Spacing.sm),
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: Spacing.md,
                      top: Spacing.sm,
                      bottom: Spacing.sm,
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.person_outline),
                        const SizedBox(width: Spacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                contact.name,
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(contact.reach),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: S.removeContact(contact.name),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: busy
                              ? null
                              : () => _remove(context, ref, contact),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: Spacing.md),
              if (list.length >= TrustedContact.maxCount)
                const StatusBanner(
                  kind: StatusKind.info,
                  message: S.contactLimitReached,
                )
              else
                const _AddContactForm(),
            ],
          );
        },
      ),
    );
  }
}

class _AddContactForm extends ConsumerStatefulWidget {
  const _AddContactForm();

  @override
  ConsumerState<_AddContactForm> createState() => _AddContactFormState();
}

class _AddContactFormState extends ConsumerState<_AddContactForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  bool _needReach = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reachMissing =
        _phone.text.trim().isEmpty && _email.text.trim().isEmpty;
    setState(() => _needReach = reachMissing);
    if (!_formKey.currentState!.validate() || reachMissing) return;
    final name = _name.text.trim();
    final editor = ref.read(trustedContactsEditorProvider.notifier);
    final added = await editor.add(
      name: name,
      phone: _phone.text,
      email: _email.text,
    );
    if (added == null || !mounted) return;
    _formKey.currentState!.reset();
    _name.clear();
    _phone.clear();
    _email.clear();
    editor.reset();
    showAppSnackBar(context, S.contactAdded(added.name));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(trustedContactsEditorProvider);
    final error = state.error;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              S.addTrustedContact,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: Spacing.md),
          ApiErrorBanner(
            error: error,
            fieldPaths: const ['name', 'phone', 'email'],
          ),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: 80,
            validator: Validators.contactName,
            decoration: InputDecoration(
              labelText: S.contactName,
              helperText: S.contactNameHelp,
              errorText: serverFieldError(error, 'name'),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            textInputAction: TextInputAction.next,
            validator: Validators.contactPhone,
            decoration: InputDecoration(
              labelText: S.contactPhone,
              hintText: '+977 9812345678',
              errorText:
                  serverFieldError(error, 'phone') ??
                  (_needReach ? S.contactReachRequired : null),
            ),
          ),
          const SizedBox(height: Spacing.md),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            validator: Validators.contactEmail,
            decoration: InputDecoration(
              labelText: S.contactEmail,
              errorText: serverFieldError(error, 'email'),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: S.addContact,
            isLoading: state.isLoading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
