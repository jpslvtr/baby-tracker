import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../theme.dart';
import 'controls.dart';

/// A tab's content in one bordered panel, with the page footer below it.
class TabPanel extends StatelessWidget {
  const TabPanel({super.key, required this.slivers});

  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: DecoratedSliver(
          decoration: panelDecoration,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 7, 14, 14),
            sliver: SliverMainAxisGroup(slivers: slivers),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            padding: const EdgeInsets.only(top: 6),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Baby Tracker',
                  style: TextStyle(fontSize: 11, color: faintText),
                ),
                TextButton(
                  onPressed: context.read<AppState>().auth.signOut,
                  child: const Text(
                    'Sign out',
                    style: TextStyle(
                      fontSize: 11,
                      color: faintText,
                      decoration: TextDecoration.underline,
                      decorationColor: faintText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
