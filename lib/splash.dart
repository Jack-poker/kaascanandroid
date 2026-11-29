import 'package:kaascan/components/soma_wave_loader.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:kaascan/onBoradingScreen.dart';

const Color myColor = Color.fromARGB(255, 0, 34, 255);
const Color myWhite = Colors.white;

class Splashscreen extends StatefulWidget {
  const Splashscreen({super.key});

  @override
  State<Splashscreen> createState() => _SplashscreenState();
}

class _SplashscreenState extends State<Splashscreen> {
  int _seconds = 6;
  late Timer _timer;

  @override
  void initState() {
    super.initState();

    _timer = Timer.periodic(const Duration(seconds: 2), (Timer timer) {
      if (_seconds == 0) {
        _goToNextPage();
      } else {
        setState(() {
          _seconds--;
        });
      }
    });
  }

  void _goToNextPage() {
    _timer.cancel();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const Onboradingscreen()),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color.fromARGB(255, 255, 60, 0),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The refined wordmark (v2): white "Soma", blue "kadi", the tap dot on the i.
            SvgPicture.asset('assets/brand/somakadi-wordmark-splash.svg', width: 250, semanticsLabel: 'Somakadi'),
            const SizedBox(height: 36),
            const SomaWaveLoader(color: Colors.white, size: 44),
          ],
        ),
      ),
    );
  }
}
