import 'package:flutter/material.dart';

void main() => runApp(const StubApp());

class StubApp extends StatelessWidget {
  const StubApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF0B0F14),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text('Вместе OS',
                  style: TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w700)),
              SizedBox(height: 16),
              Text('Заглушка лаунчера — железо проверено, UI починим следом',
                  style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 28)),
            ],
          ),
        ),
      ),
    );
  }
}
