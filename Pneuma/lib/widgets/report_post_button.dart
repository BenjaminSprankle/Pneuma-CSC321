import 'package:flutter/material.dart';
import '../models/app_store.dart';
import '../models/community_safety.dart';
import '../screens/community_screens.dart';

class ReportPostButton extends StatelessWidget {
  const ReportPostButton({super.key, required this.store, required this.post});
  final AppStore store;
  final Post post;
  @override
  Widget build(BuildContext context) => post.draft
      ? const SizedBox.shrink()
      : ReportContentButton(
          store: store,
          target: ReportTarget(ReportKind.post, post.id),
        );
}
