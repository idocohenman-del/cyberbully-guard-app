import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'alerts_controller.dart';
import 'weekly_summary_screen.dart';

/// Dashboard entry for "This week at a glance".
class WeeklySummaryEntry extends StatelessWidget {
  const WeeklySummaryEntry({super.key, required this.controller, this.onOpenReports});
  final AlertsController controller;
  final void Function(int tab)? onOpenReports;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.calendar_view_week_outlined),
          title: const Text('This week at a glance'),
          subtitle: const Text('Categories and children, compared with last week'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  WeeklySummaryScreen(controller: controller, onOpenReports: onOpenReports),
            ),
          ),
        ),
      ),
    );
  }
}
