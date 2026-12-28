import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'phone_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Slide {
  const _Slide(this.icon, this.color, this.title, this.text);
  final IconData icon;
  final Color color;
  final String title;
  final String text;
}

const _slides = [
  _Slide(Icons.handshake_rounded, AppColors.green, 'Vendez et achetez en toute confiance',
      'Les producteurs de Missolé publient leurs récoltes, les transformateurs de Douala commandent. Chacun ne voit que le code de l’autre : MARCHE.CM fait le lien.'),
  _Slide(Icons.warehouse_rounded, AppColors.flash, 'Un point de collecte, deux jours par semaine',
      'Le mardi et le vendredi, le producteur dépose son lot à Missolé. Il est pesé et contrôlé, puis un transporteur partenaire le livre à Douala l’après-midi.'),
  _Slide(Icons.lock_rounded, AppColors.blue, 'Un paiement qui protège les deux',
      'Le transformateur paie par Mobile Money. L’argent reste bloqué jusqu’à la livraison, prouvée par son code de réception, puis il est versé au producteur.'),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _controller.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const PhoneScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: [
                  const BrandLogoSmall(),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const PhoneScreen())),
                    child: const Text('Passer'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) {
                  final s = _slides[i];
                  return LayoutBuilder(
                    builder: (context, box) {
                      final circle = (box.maxHeight * 0.38).clamp(96.0, 180.0);
                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(28),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: (box.maxHeight - 56).clamp(0.0, double.infinity)),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: circle,
                                height: circle,
                                decoration: BoxDecoration(color: s.color.withValues(alpha: 0.1), shape: BoxShape.circle),
                                child: Icon(s.icon, size: circle * 0.53, color: s.color),
                              ),
                              const SizedBox(height: 28),
                              Text(s.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, height: 1.2)),
                              const SizedBox(height: 12),
                              Text(s.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15.5, color: AppColors.muted, height: 1.45)),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? AppColors.green : AppColors.line,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: FilledButton(
                onPressed: _next,
                child: Text(_page == _slides.length - 1 ? 'Commencer' : 'Suivant'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BrandLogoSmall extends StatelessWidget {
  const BrandLogoSmall({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.storefront_rounded, color: AppColors.green),
        SizedBox(width: 6),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'MARCHE', style: TextStyle(color: AppColors.green)),
            TextSpan(text: '.CM', style: TextStyle(color: AppColors.gold)),
          ]),
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }
}
