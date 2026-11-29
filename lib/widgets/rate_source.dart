import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'app_message.dart';

String publishedPeriod(
  MaterialLocalizations dates,
  DateTime start,
  DateTime? end,
) {
  if (end == null) return dates.formatShortDate(start);
  if (start.day == 1 &&
      start.year == end.year &&
      start.month == end.month &&
      end.day == DateTime(start.year, start.month + 1, 0).day) {
    return dates.formatMonthYear(start);
  }
  return '${dates.formatShortDate(start)} – ${dates.formatShortDate(end)}';
}

String rateSourceName(String? sourceType) => switch (sourceType) {
  'doe_residential' => 'DOE residential workbook',
  'admin_verified' => 'Admin-reviewed publication',
  _ => 'Legacy entry',
};

class RateSourceLink extends StatelessWidget {
  const RateSourceLink({
    super.key,
    required this.url,
    required this.sourceType,
    this.chipStyle,
  });

  final String? url;
  final String? sourceType;
  final ButtonStyle? chipStyle;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return const SizedBox.shrink();
    }
    final label = rateSourceName(sourceType);
    final link = TextButton(
      style:
          chipStyle ??
          TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            alignment: AlignmentDirectional.centerStart,
          ),
      onPressed: () async {
        final opened = await UrlLauncherPlatform.instance.launchUrl(
          uri.toString(),
          const LaunchOptions(webOnlyWindowName: '_blank'),
        );
        if (!opened && context.mounted) {
          showTemporaryMessage(context, 'Could not open the rate source.');
        }
      },
      child: chipStyle != null
          ? const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Source',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: 5),
                Icon(AppIcons.externalLink, size: 13),
              ],
            )
          : Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                decoration: TextDecoration.underline,
              ),
            ),
    );
    return chipStyle == null ? link : Tooltip(message: label, child: link);
  }
}
