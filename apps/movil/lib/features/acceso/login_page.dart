import 'package:carpool_data/carpool_data.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'cerrar_sesion.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  String? _error;
  bool _entrando = false;

  @override
  void dispose() {
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_correo.text.trim().isEmpty || _clave.text.isEmpty) {
      setState(() => _error = 'Escribe tu correo y tu contraseña');
      return;
    }
    setState(() {
      _entrando = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider)
          .signInWithEmailAndPassword(
            email: _correo.text.trim(),
            password: _clave.text,
          );
    } on FirebaseAuthException catch (e) {
      _error = switch (e.code) {
        'user-disabled' => 'Esta cuenta está desactivada',
        'too-many-requests' => 'Demasiados intentos; espera un momento',
        'network-request-failed' => 'Sin conexión; revisa tu internet',
        _ => 'Correo o contraseña incorrectos',
      };
    } catch (_) {
      _error = 'No se pudo iniciar sesión';
    }
    if (mounted) setState(() => _entrando = false);
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sesionProvider);
    // Hay un usuario autenticado, pero no puede usar la app: sin documento,
    // `activo: false` o lectura denegada por las reglas (cuenta desactivada).
    final desactivada = sesion.value != null && !sesion.value!.activo;
    final fallo = sesion.hasError;
    final error = Theme.of(context).colorScheme.error;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Transporte U',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 24),
                if (desactivada || fallo) ...[
                  Text(
                    desactivada
                        ? 'Cuenta desactivada'
                        : 'No se pudo cargar tu sesión',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: error),
                  ),
                  if (desactivada) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Habla con tu administrador para reactivarla.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () => cerrarSesion(ref),
                    child: const Text('Cerrar sesión'),
                  ),
                ] else ...[
                  TextField(
                    controller: _correo,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _clave,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _entrar(),
                    decoration: const InputDecoration(labelText: 'Contraseña'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _entrando ? null : _entrar,
                    child: Text(_entrando ? 'Entrando…' : 'Entrar'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
