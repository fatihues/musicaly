import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// BackdropFilter ile buzlu cam (glassmorphism) panel.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.borderRadius,
    this.blurSigma = 22,
    this.opacity = 0.14,
    this.border,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final double opacity;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated.withValues(alpha: opacity + 0.68),
            borderRadius: borderRadius,
            border:
                border ??
                Border.all(color: Colors.white.withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.08),
                blurRadius: 22,
                spreadRadius: -12,
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Alt bar ve mini oynatıcı için degrade + cam üstü.
class GlassBottomChrome extends StatelessWidget {
  const GlassBottomChrome({
    super.key,
    required this.child,
    this.extraTopPadding = 0,
  });

  final Widget child;
  final double extraTopPadding;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.background.withValues(alpha: 0),
                    AppColors.background.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: extraTopPadding, bottom: bottom),
            child: GlassPanel(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
