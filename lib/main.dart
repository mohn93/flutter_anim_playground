// ignore: depend_on_referenced_packages — dev-only QA probe, no-op in release.
import 'package:agent_wires_probe/agent_wires_probe.dart';
import 'package:flutter/material.dart';

import 'playgrounds/component_animation.dart';
import 'playgrounds/drag_release.dart';
import 'playgrounds/dynamic_island_timer.dart';
import 'playgrounds/interactive_target.dart';
import 'playgrounds/spring_vs_curves.dart';

void main() {
  // Registers ext.qa.* VM-service extensions for agent-driven QA.
  // No-op in release builds.
  AgentWiresProbe.install();
  runApp(const AnimPlaygroundApp());
}

class AnimPlaygroundApp extends StatelessWidget {
  const AnimPlaygroundApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Anim Playground',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF7C5CFF),
        scaffoldBackgroundColor: const Color(0xFF0E0E12),
      ),
      navigatorObservers: [AgentWiresProbe.routeTracker.createObserver()],
      home: const PlaygroundHome(),
    );
  }
}

class PlaygroundHome extends StatelessWidget {
  const PlaygroundHome({super.key});

  @override
  Widget build(BuildContext context) {
    final demos = <_Demo>[
      _Demo(
        title: 'Spring vs Curves',
        subtitle:
            'Two animation drivers side-by-side on a single shared chart',
        builder: (_) => const SpringVsCurvesScreen(),
      ),
      _Demo(
        title: 'Notification drop-in',
        subtitle:
            'A notification card slides into view — spring overshoot vs curve glide',
        builder: (_) => const ComponentAnimationScreen(),
      ),
      _Demo(
        title: 'Chase the target',
        subtitle:
            'Click or drag — see how each animation handles a moving target',
        builder: (_) => const InteractiveTargetScreen(),
      ),
      _Demo(
        title: 'Drag & release',
        subtitle:
            'Flick a card and let go — spring carries velocity, curve doesn\'t',
        builder: (_) => const DragReleaseScreen(),
      ),
      _Demo(
        title: 'Dynamic Island timer',
        subtitle:
            'Drag the tape dial to set a timer — flick, decelerate, snap to the minute',
        builder: (_) => const DynamicIslandTimerScreen(),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Animation Playground'),
        centerTitle: false,
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(24),
        itemCount: demos.length,
        separatorBuilder: (_, i) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final d = demos[i];
          return Material(
            color: const Color(0xFF1A1A22),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: d.builder),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            d.subtitle,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: Colors.white60),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white54),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Demo {
  _Demo({required this.title, required this.subtitle, required this.builder});
  final String title;
  final String subtitle;
  final WidgetBuilder builder;
}
