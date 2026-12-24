import 'package:flutter/material.dart';

class TabPanel extends StatelessWidget {
  const TabPanel({super.key, required this.slivers});

  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        sliver: SliverMainAxisGroup(slivers: slivers),
      ),
    ],
  );
}
