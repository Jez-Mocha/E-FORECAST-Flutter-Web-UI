import 'dart:math' as math;

import 'package:flutter/material.dart';

class ResponsiveHeader extends StatelessWidget {
  const ResponsiveHeader({super.key, required this.title, this.action});

  final Widget title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final control = action;
    if (control == null) return title;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), control],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: title),
            const SizedBox(width: 16),
            control,
          ],
        );
      },
    );
  }
}

class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({
    super.key,
    required this.children,
    required this.maxColumns,
    required this.minCardWidth,
    this.gap = 16,
  });

  final List<Widget> children;
  final int maxColumns;
  final double minCardWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ((constraints.maxWidth + gap) / (minCardWidth + gap))
            .floor()
            .clamp(1, maxColumns);
        final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

/// Keeps the page vertical while allowing a wide table to pan independently.
class ScrollableDataTable extends StatefulWidget {
  const ScrollableDataTable({
    super.key,
    required this.child,
    this.minWidth = 0,
    this.bottomPadding = 0,
  });

  final Widget child;
  final double minWidth;
  final double bottomPadding;

  @override
  State<ScrollableDataTable> createState() => _ScrollableDataTableState();
}

class _ScrollableDataTableState extends State<ScrollableDataTable> {
  final _controller = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.only(bottom: widget.bottomPadding),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: math.max(widget.minWidth, constraints.maxWidth),
            ),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}
