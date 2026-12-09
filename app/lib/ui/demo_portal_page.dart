import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';

/// Shows why a portal feature is unavailable for the demo account.
final class DemoPortalPage extends StatelessWidget {
  const DemoPortalPage({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const DemoPortalNote(),
      );
}

/// Displays the portal availability message in a page or sign-in form.
final class DemoPortalNote extends StatelessWidget {
  const DemoPortalNote({super.key});

  static bool applies(BuildContext context) =>
      context.select<AuthController?, bool>((auth) => auth?.isDemo ?? false);

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('В демо-режиме портал недоступен',
              textAlign: TextAlign.center),
        ),
      );
}
