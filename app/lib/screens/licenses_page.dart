import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/controls.dart';

const _geoNames = 'geonames';

/// What the app is built on, by the names people know.
const _main = {
  'Charts': 'fl_chart',
  'Firebase Authentication': 'firebase_auth',
  'Firebase Firestore': 'cloud_firestore',
  'Flutter': 'flutter',
  'Google Sign-In': 'google_sign_in',
  'Place Names': _geoNames,
  'Sign in with Apple': 'sign_in_with_apple',
};

/// The license texts for each package.
Future<Map<String, List<String>>> _loadLicenses() async {
  final byPackage = {
    _geoNames: [
      'The places in the time zone search come from GeoNames, '
          'https://www.geonames.org, under the Creative Commons Attribution '
          '4.0 License, https://creativecommons.org/licenses/by/4.0/. They '
          'were shortened and put in a new format.',
    ],
  };
  await for (final license in LicenseRegistry.licenses) {
    final text = license.paragraphs.map((part) => part.text).join('\n\n');
    for (final package in license.packages) {
      byPackage.putIfAbsent(package, () => []).add(text);
    }
  }
  return byPackage;
}

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

/// The open source software in the app. Each license asks to be included.
class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  final _licenses = _loadLicenses();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Licenses')),
    body: FutureBuilder(
      future: _licenses,
      builder: (context, snapshot) {
        final licenses = snapshot.data;
        if (licenses == null) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Section.rows(
              note:
                  'Burp Log is built with this open source software and data.',
              rows: [
                for (final MapEntry(key: name, value: package) in _main.entries)
                  SettingRow(
                    name,
                    onTap: () => _open(
                      context,
                      _LicensePage(name, licenses[package] ?? const []),
                    ),
                  ),
                SettingRow(
                  'Other software',
                  onTap: () => _open(context, _OtherLicensesPage(licenses)),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _OtherLicensesPage extends StatelessWidget {
  const _OtherLicensesPage(this.licenses);

  final Map<String, List<String>> licenses;

  @override
  Widget build(BuildContext context) {
    final packages =
        licenses.keys.toSet().difference(_main.values.toSet()).toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Other Software')),
      body: ListView.builder(
        itemCount: packages.length,
        itemBuilder: (context, index) => SettingRow(
          packages[index],
          onTap: () => _open(
            context,
            _LicensePage(packages[index], licenses[packages[index]]!),
          ),
        ),
      ),
    );
  }
}

class _LicensePage extends StatelessWidget {
  const _LicensePage(this.name, this.texts);

  final String name;
  final List<String> texts;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name)),
    body: ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: texts.length,
      separatorBuilder: (_, _) => const Divider(height: 32),
      itemBuilder: (_, index) => Text(
        texts[index],
        style: TextStyle(fontSize: 12, color: context.colors.mutedText),
      ),
    ),
  );
}
