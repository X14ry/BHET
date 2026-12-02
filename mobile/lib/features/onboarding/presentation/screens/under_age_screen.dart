import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/empty_state.dart';

/// Stop screen for under-18s. There is deliberately no way forward to
/// registration.
class UnderAgeScreen extends StatelessWidget {
  const UnderAgeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false),
      body: SafeArea(
        top: false,
        child: EmptyState(
          icon: Icons.do_not_disturb_on_outlined,
          title: S.underAgeTitle,
          message: S.underAgeBody,
          secondaryLabel: S.backToStart,
          onSecondary: () => context.go(AppRoutes.welcome),
        ),
      ),
    );
  }
}
