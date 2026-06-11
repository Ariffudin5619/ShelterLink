import 'package:flutter/material.dart';

// Collection of reusable skeleton components used across the app.
// These intentionally avoid third-party skeleton packages and use
// simple containers with soft grey tones and rounded corners so they
// are compatible across Flutter SDKs. Subtle animations are applied
// via flutter_animate where the widget is used (SkeletonWrapper).

const _sColor = Color(0xFFECECEC);
const _sDark = Color(0xFFDDDDDD);

Widget _box({double height = 12, double width = double.infinity, double radius = 12}) {
  return Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [_sColor, _sDark],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class LoginSkeleton extends StatelessWidget {
  const LoginSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(alignment: Alignment.centerLeft, child: _box(width: 120, height: 22, radius: 8)),
          const SizedBox(height: 16),
          _box(height: 48, radius: 12),
          const SizedBox(height: 12),
          _box(height: 48, radius: 12),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _box(width: 100, height: 28, radius: 12),
              _box(width: 100, height: 28, radius: 12),
            ],
          ),
          const SizedBox(height: 12),
          _box(height: 52, radius: 12),
        ],
      ),
    );
  }
}

class CardSkeleton extends StatelessWidget {
  final double height;
  final double radius;
  const CardSkeleton({super.key, this.height = 140, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: _sColor,
        borderRadius: BorderRadius.circular(radius),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _box(width: 120, height: 18, radius: 8),
          const SizedBox(height: 12),
          _box(height: 12),
          const SizedBox(height: 8),
          _box(height: 12),
          const SizedBox(height: 8),
          _box(width: 80, height: 12),
        ],
      ),
    );
  }
}

class ShelterListSkeleton extends StatelessWidget {
  final int count;
  const ShelterListSkeleton({super.key, this.count = 4});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        count,
        (i) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
            children: [
              Container(
                width: 92,
                height: 72,
                decoration: BoxDecoration(color: _sColor, borderRadius: BorderRadius.circular(12)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _box(width: double.infinity, height: 16, radius: 8),
                    const SizedBox(height: 8),
                    _box(width: 160, height: 12, radius: 8),
                    const SizedBox(height: 8),
                    _box(width: 80, height: 12, radius: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: const [
            Expanded(child: CardSkeleton(height: 120)),
            SizedBox(width: 12),
            Expanded(child: CardSkeleton(height: 120)),
          ],
        ),
        const SizedBox(height: 12),
        CardSkeleton(height: 200),
      ],
    );
  }
}

class ReportSkeleton extends StatelessWidget {
  const ReportSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _box(width: double.infinity, height: 20, radius: 12),
        const SizedBox(height: 12),
        _box(width: double.infinity, height: 14, radius: 8),
        const SizedBox(height: 8),
        _box(width: double.infinity, height: 14, radius: 8),
        const SizedBox(height: 12),
        CardSkeleton(height: 140),
      ],
    );
  }
}
