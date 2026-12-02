import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/bhet_text_field.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/page_header.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';

/// Wallet (Figma "Wallet"): a dark teal balance card, "Top up" (through
/// eSewa) and the transactions. Refunds of cancelled bookings land here.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  Future<void> _topUp(BuildContext context, WidgetRef ref) async {
    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useRootNavigator: true,
      builder: (_) => const _TopUpSheet(),
    );
    if (amount == null || !context.mounted) return;
    final result = await ref
        .read(bookingActionsProvider.notifier)
        .topUp(context, amount);
    if (!context.mounted || result is! Payment) return;
    showAppSnackBar(context, switch (result.status) {
      PaymentStatus.complete => S.topUpDone,
      PaymentStatus.failed => S.paymentCancelled,
      PaymentStatus.pending => S.paymentPending,
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(walletProvider);
    final actions = ref.watch(bookingActionsProvider);
    Future<void> refresh() => ref.refresh(walletProvider.future);
    return Scaffold(
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            0,
            Spacing.lg,
            Spacing.xl,
          ),
          children: [
            const PageHeader(eyebrow: S.walletEyebrow, title: S.wallet),
            const SizedBox(height: Spacing.lg),
            ...wallet.when(
              skipLoadingOnRefresh: true,
              loading: () => const [Center(child: CircularProgressIndicator())],
              error: (error, _) => [ErrorState.from(error, onRetry: refresh)],
              data: (w) => [
                _BalanceCard(balance: w.balanceNpr),
                const SizedBox(height: Spacing.md),
                ApiErrorBanner(error: actions.error),
                BhetButton.primary(
                  label: S.topUp,
                  icon: Icons.add_rounded,
                  isLoading: actions.isLoading,
                  onPressed: () => _topUp(context, ref),
                ),
                if (w.testMode) ...[
                  const SizedBox(height: Spacing.md),
                  const StatusBanner(
                    kind: StatusKind.info,
                    message: S.esewaTestMode,
                  ),
                ],
                const SectionHeader(title: S.transactions),
                if (w.entries.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: S.noTransactions,
                    message: S.topUpRange,
                  )
                else
                  BhetCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < w.entries.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 72),
                          _EntryTile(entry: w.entries[i]),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(Spacing.lg),
        decoration: const BoxDecoration(
          borderRadius: Radii.cardAll,
          gradient: LinearGradient(
            colors: [BhetColors.tealDark, BhetColors.teal],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ExcludeSemantics(
                  child: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Flexible(
                  child: Text(
                    S.balance,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                S.rupees(balance),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final WalletEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final incoming = entry.amountNpr >= 0;
    final amount = incoming
        ? '+ ${S.rupees(entry.amountNpr)}'
        : '- ${S.rupees(-entry.amountNpr)}';
    return MergeSemantics(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: incoming
              ? scheme.secondaryContainer
              : scheme.surfaceContainerHigh,
          child: Icon(switch (entry.type) {
            WalletEntryType.topUp => Icons.add_card_rounded,
            WalletEntryType.refund => Icons.undo_rounded,
            WalletEntryType.payment => Icons.confirmation_number_outlined,
          }, color: incoming ? scheme.secondary : scheme.onSurfaceVariant),
        ),
        title: Text(entry.description),
        subtitle: Text(
          DateFormat('d MMM y, h:mm a').format(entry.createdAt.toLocal()),
        ),
        trailing: Text(
          amount,
          style: theme.textTheme.titleSmall?.copyWith(
            color: incoming ? scheme.secondary : scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Pick or type an amount; returns it (whole rupees) or null.
class _TopUpSheet extends StatefulWidget {
  const _TopUpSheet();

  @override
  State<_TopUpSheet> createState() => _TopUpSheetState();
}

class _TopUpSheetState extends State<_TopUpSheet> {
  static const _presets = [500, 1000, 2000];
  final _amount = TextEditingController(text: '1000');
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = int.tryParse(_amount.text);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.lg,
        0,
        Spacing.lg,
        Spacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                S.topUpTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: Spacing.md),
            Wrap(
              spacing: Spacing.sm,
              children: [
                for (final p in _presets)
                  BhetChip(
                    label: S.rupees(p),
                    selected: current == p,
                    onSelected: (_) => setState(() => _amount.text = '$p'),
                  ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            BhetTextField(
              controller: _amount,
              label: S.topUpAmount,
              helperText: S.topUpRange,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return n == null || n < 100 || n > 25000 ? S.topUpRange : null;
              },
            ),
            const SizedBox(height: Spacing.md),
            BhetButton.primary(
              label: S.payWithEsewa,
              icon: Icons.lock_outline_rounded,
              onPressed: () {
                if (_form.currentState?.validate() ?? false) {
                  Navigator.pop(context, int.parse(_amount.text));
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
