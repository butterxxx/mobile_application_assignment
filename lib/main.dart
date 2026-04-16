import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
//import 'loginpage.dart';
import 'recyclingcenterlistpage.dart';

const String supabaseUrl = 'https://cdtfjhiibyamltedncwt.supabase.co';
const String supabaseAnonKey = 'sb_publishable_g3jc_MaKgmYBpt2pCngCtg_V63xQ_ui';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'EcoScan',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      //home: const LoginPage(),
        home: const RecyclingCenterListPage(),
    );
  }
}