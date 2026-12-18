import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'cubit/gps_fusion_cubit.dart';
import 'screens/gps_fusion_screen.dart';

void main() {
  runApp(const HighAccuracyGpsApp());
}

class HighAccuracyGpsApp extends StatelessWidget {
  const HighAccuracyGpsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'High-Accuracy GPS',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      // Wrap your screen in a BlocProvider
      home: BlocProvider(
        create: (context) => GpsFusionCubit(),
        child: const GpsFusionScreen(),
      ),
    );
  }
}
