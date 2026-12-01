import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class EForecastMark extends StatelessWidget {
  const EForecastMark({super.key, required this.size, required this.radius});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final artworkSize = size * 1.34;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFFEFEFE),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: OverflowBox(
          minWidth: artworkSize,
          maxWidth: artworkSize,
          minHeight: artworkSize,
          maxHeight: artworkSize,
          child: SvgPicture.asset(
            'web/icons/eforecast_logo.svg',
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}
