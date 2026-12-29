import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_providers.dart';
import 'routing/app_router.dart';
import 'shared/widgets/common_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const ProviderScope(child: ChaukathApp()));
}

class ChaukathApp extends ConsumerStatefulWidget {
  const ChaukathApp({super.key});

  @override
  ConsumerState<ChaukathApp> createState() => _ChaukathAppState();
}

class _ChaukathAppState extends ConsumerState<ChaukathApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!AppConfig.useMockData) {
        await ref.read(authProvider.notifier).restoreSession();
        if (ref.read(authProvider).isAuthenticated) {
          appRouter.go('/home');
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    if (!AppConfig.useMockData && auth.isRestoring) {
      return MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const Scaffold(
          backgroundColor: AppColors.primaryBg,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChaukathLogoMark(size: 56),
                SizedBox(height: 18),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.primaryAccent,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
    );
  }
}
