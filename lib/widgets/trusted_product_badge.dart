import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Badge displaying a verified icon and "Trusted" label beside product prices.
class TrustedProductBadge extends StatelessWidget {
  final bool compact;

  const TrustedProductBadge({
    super.key,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 8,
        vertical: compact ? 2 : 3.5,
      ),
      decoration: BoxDecoration(
        color: AppTheme.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.success.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_rounded,
            size: compact ? 10.5 : 14,
            color: AppTheme.success,
          ),
          SizedBox(width: compact ? 2.5 : 4),
          Text(
            'Trusted',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: compact ? 9 : 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.success,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}
