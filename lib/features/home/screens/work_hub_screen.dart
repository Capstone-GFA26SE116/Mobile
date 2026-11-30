import 'package:flutter/material.dart';

import '../../projects/screens/projects_screen.dart';
import '../../groups/screens/groups_screen.dart';

class WorkHubScreen extends StatefulWidget {
  const WorkHubScreen({super.key});
  @override
  State<WorkHubScreen> createState() => _WorkHubState();
}

class _WorkHubState extends State<WorkHubScreen> {
  int index = 0;
  bool openedGroups = false;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('Projects')),
          ButtonSegment(value: 1, label: Text('Groups')),
        ],
        selected: {index},
        onSelectionChanged: (s) => setState(() {
          index = s.single;
          openedGroups |= index == 1;
        }),
      ),
      Expanded(
        child: IndexedStack(
          index: index,
          children: [
            const ProjectsScreen(),
            if (openedGroups) const GroupsScreen() else const SizedBox.shrink(),
          ],
        ),
      ),
    ],
  );
}
