import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';

class MagicSplashScreen extends StatefulWidget {
  const MagicSplashScreen({super.key, required this.nextScreen});

  final Widget nextScreen;

  @override
  State<MagicSplashScreen> createState() => _MagicSplashScreenState();
}

class _MagicSplashScreenState extends State<MagicSplashScreen>
    with TickerProviderStateMixin {
  static const List<String> _arabicQuotes = [
    'دواؤك أقرب إليك مما تتخيل.. نصلك بأقرب صيدلية في لحظات.',
    'صحتك أمانة.. روشتتك تصل لكل صيدليات منطقتك بضغطة واحدة.',
    'لا داعي لعناء البحث.. دع الصيدليات تتسابق لخدمتك وتوفير علاجك.',
    'معاً نحو رعاية صحية أسرع، أوضح، وأكثر طمأنينة لك ولأسرتك.',
    'كل دقيقة تهم.. نربطك مباشرة بالصيدلية التي يتوفر بها دواؤك الآن.',
    'راحة بالك تبدأ من هنا.. صوّر روشتتك واترك الباقي علينا.',
    'تقنية ذكية في خدمة الإنسان.. للوصول السريع والآمن لكل دواء.',
    'أينما كنت، أقرب صيدلية مستعدة لتلبية احتياجك بكل اهتمام.',
  ];

  static const List<String> _englishQuotes = [
    'Your medication is closer than you think. Reaching nearby pharmacies in seconds.',
    'One tap sends your prescription to every participating pharmacy around you.',
    'Skip the long search. Let nearby pharmacies confirm availability fast.',
    'Faster, clearer, and stress-free pharmacy connections for you and your family.',
    'Every minute matters. Connect directly with the closest pharmacy that has your items.',
    'Peace of mind starts here. Snap your prescription and let us handle the rest.',
    'Smart technology serving people with fast and reliable pharmacy access.',
    'Wherever you are, the nearest pharmacy is ready to assist you promptly.',
  ];

  late final int _quoteIndex;
  late final AnimationController _pulseController;
  late final AnimationController _particleController;
  Timer? _typingTimer;
  Timer? _autoProceedTimer;

  int _visibleChars = 0;
  bool _navigated = false;

  String get _selectedQuote => AppLocale.isArabic
      ? _arabicQuotes[_quoteIndex]
      : _englishQuotes[_quoteIndex];

  @override
  void initState() {
    super.initState();
    _quoteIndex = Random().nextInt(_arabicQuotes.length);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();

    _startMagicTyping();
  }

  void _startMagicTyping() {
    const charInterval = Duration(milliseconds: 38);
    _typingTimer = Timer.periodic(charInterval, (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final targetLength = _selectedQuote.length;
      if (_visibleChars < targetLength) {
        setState(() {
          _visibleChars++;
        });
      } else {
        timer.cancel();
        _autoProceedTimer = Timer(const Duration(milliseconds: 1250), _goNext);
      }
    });
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    _typingTimer?.cancel();
    _autoProceedTimer?.cancel();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 650),
        pageBuilder: (_, _, _) => widget.nextScreen,
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _autoProceedTimer?.cancel();
    _pulseController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quote = _selectedQuote;
    final clampedChars = _visibleChars.clamp(0, quote.length);
    final displayedText = quote.substring(0, clampedChars);
    final isTypingDone = clampedChars >= quote.length;

    return GestureDetector(
      onTap: _goNext,
      child: Scaffold(
        body: Stack(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    AppColors.bgDeep,
                    AppColors.bgMid,
                    AppColors.bgClinicalTeal,
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _particleController,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _MagicParticlesPainter(
                      progress: _particleController.value,
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 24,
                ),
                child: Column(
                  children: [
                    Align(
                      alignment: AppLocale.isArabic
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _goNext,
                        icon: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                        label: Text(
                          AppLocale.text('دخول سريع', 'Quick skip'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        final scale = 1.0 + (_pulseController.value * 0.06);
                        final glowAlpha = 0.22 + (_pulseController.value * 0.18);
                        return Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 108,
                            height: 108,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [
                                  AppColors.primaryEmerald,
                                  AppColors.royalSapphire,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primaryEmerald.withValues(
                                    alpha: glowAlpha,
                                  ),
                                  blurRadius: 36,
                                  spreadRadius: 8,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.local_pharmacy_rounded,
                              size: 54,
                              color: Colors.white,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 22),
                    Text(
                      AppLocale.appName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppLocale.text(
                        'شبكة الصيدليات الذكية الفورية',
                        'Smart Instant Pharmacy Network',
                      ),
                      style: const TextStyle(
                        color: AppColors.softMint,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 36),
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 132),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        color: Colors.white.withValues(alpha: 0.07),
                        border: Border.all(
                          color: AppColors.primaryEmerald.withValues(
                            alpha: 0.35,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryEmerald.withValues(
                              alpha: 0.10,
                            ),
                            blurRadius: 28,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              colors: [
                                AppColors.textPrimary,
                                AppColors.softMint,
                                AppColors.clinicalBlue,
                              ],
                            ).createShader(bounds),
                            child: RichText(
                              textAlign: TextAlign.center,
                              textDirection: AppLocale.direction,
                              text: TextSpan(
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  height: 1.65,
                                  color: Colors.white,
                                ),
                                children: [
                                  TextSpan(text: displayedText),
                                  if (!isTypingDone)
                                    const TextSpan(
                                      text: ' |',
                                      style: TextStyle(
                                        color: AppColors.softMint,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 140,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: quote.isEmpty
                              ? 1
                              : clampedChars / quote.length,
                          minHeight: 4,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.primaryEmerald,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MagicParticlesPainter extends CustomPainter {
  _MagicParticlesPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    const count = 18;
    for (var i = 0; i < count; i++) {
      final seed = i * 1.6180339;
      final x = ((sin(seed * 7.3) + 1) / 2) * size.width;
      final baseY = ((cos(seed * 4.1) + 1) / 2) * size.height;
      final y = (baseY - (progress * size.height * 0.35)) % size.height;
      final radius = 1.6 + (i % 3) * 1.1;
      final alpha = 0.12 + ((sin((progress * 2 * pi) + i) + 1) / 2) * 0.22;

      paint.color = (i.isEven ? AppColors.softMint : AppColors.clinicalBlue)
          .withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MagicParticlesPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}