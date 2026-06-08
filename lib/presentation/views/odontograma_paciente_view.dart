import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:math'; // <-- LIBRERÍA CRÍTICA
import '../viewmodels/odontograma_viewmodel.dart';
import '../../services/auth_service.dart';

class OdontogramaPacienteView extends StatefulWidget {
  const OdontogramaPacienteView({super.key});

  @override
  State<OdontogramaPacienteView> createState() => _OdontogramaPacienteViewState();
}

class _OdontogramaPacienteViewState extends State<OdontogramaPacienteView> {
  final OdontogramaViewModel _viewModel = OdontogramaViewModel();
  bool _isLoading = true;
  String? _error;

  final List<int> _dientesSuperiores = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];
  final List<int> _dientesInferiores = [32, 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17];

  @override
  void initState() {
    super.initState();
    _cargarDatos();
    _viewModel.addListener(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _cargarDatos() async {
    try {
      final idUsuario = context.read<AuthService>().currentUser?.id;
      if (idUsuario == null) throw Exception("Sesión no encontrada.");

      final res = await Supabase.instance.client
          .from('paciente')
          .select('id_paciente')
          .eq('id_usuario', idUsuario)
          .maybeSingle();

      if (res == null) throw Exception("No se encontró un perfil de paciente activo.");

      final idPaciente = res['id_paciente'];
      await _viewModel.cargarOdontograma(idPaciente);

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Color _obtenerColorDiente(String diagnostico) {
    switch (diagnostico) {
      case 'Caries': return Colors.red;
      case 'Obturado': return Colors.blue;
      case 'Ausente': return Colors.grey;
      case 'Corona': return Colors.orange;
      case 'Sano':
      default: return Colors.white;
    }
  }

  Widget _leyenda(String texto, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16, height: 16,
          decoration: BoxDecoration(
            color: color,
            border: Border.all(color: Colors.black87),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(texto, style: const TextStyle(fontWeight: FontWeight.w500)),
      ],
    );
  }

  // ==========================================
  // 🦷 MOTOR DE RENDERIZADO DEL ARCO DENTAL (MODO LECTURA)
  // ==========================================
  Widget _buildArcoDental(List<int> dientes, bool esSuperior) {
    final List<Map<String, double>> posiciones = [
      {'x': 25,  'y': 250, 'angle': -1.57}, 
      {'x': 25,  'y': 200, 'angle': -1.40}, 
      {'x': 30,  'y': 150, 'angle': -1.20}, 
      {'x': 45,  'y': 105, 'angle': -0.90}, 
      {'x': 65,  'y': 65,  'angle': -0.60}, 
      {'x': 95,  'y': 35,  'angle': -0.40}, 
      {'x': 130, 'y': 15,  'angle': -0.15}, 
      {'x': 170, 'y': 5,   'angle': -0.05}, 
      {'x': 210, 'y': 5,   'angle': 0.05},  
      {'x': 250, 'y': 15,  'angle': 0.15},  
      {'x': 285, 'y': 35,  'angle': 0.40},  
      {'x': 315, 'y': 65,  'angle': 0.60},  
      {'x': 335, 'y': 105, 'angle': 0.90},  
      {'x': 350, 'y': 150, 'angle': 1.20},  
      {'x': 355, 'y': 200, 'angle': 1.40},  
      {'x': 355, 'y': 250, 'angle': 1.57},  
    ];

    return SizedBox(
      width: 420, 
      height: 310, 
      child: Stack(
        clipBehavior: Clip.none,
        children: List.generate(dientes.length, (index) {
          final diente = dientes[index];
          // ⚠️ Importante: Aquí se usa _viewModel en lugar de _odontogramaViewModel
          final diagnostico = _viewModel.obtenerDiagnostico(diente); 
          final color = _obtenerColorDiente(diagnostico);

          final pos = posiciones[index];
          final double posX = pos['x']!;
          final double posY = esSuperior ? pos['y']! : 250 - pos['y']!;
          final double angulo = esSuperior ? pos['angle']! : -pos['angle']!;

          return Positioned(
            left: posX,
            top: posY,
            child: Transform.rotate(
              angle: angulo,
              child: Container(
                width: 36, 
                height: 52, 
                decoration: BoxDecoration(
                  color: color,
                  border: Border.all(color: Colors.black87, width: 1.5),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(esSuperior ? 8 : 16),
                    bottom: Radius.circular(esSuperior ? 16 : 8),
                  ),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 4, offset: const Offset(2, 2))
                  ]
                ),
                child: Center(
                  child: Text(
                    '$diente',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: color == Colors.white ? Colors.black87 : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Odontograma 3D'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
              : Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Text(
                        'Escaneo actual de tu dentadura. Haz zoom o desliza para ver los detalles.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontStyle: FontStyle.italic),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Wrap(
                        spacing: 12, runSpacing: 8, alignment: WrapAlignment.center,
                        children: [
                          _leyenda('Sano', Colors.white),
                          _leyenda('Caries', Colors.red),
                          _leyenda('Obturado', Colors.blue),
                          _leyenda('Ausente', Colors.grey),
                          _leyenda('Corona', Colors.orange),
                        ],
                      ),
                    ),
                    const Divider(height: 30),
                    Expanded(
                      // InteractiveViewer para el jugador/paciente
                      child: InteractiveViewer(
                        boundaryMargin: const EdgeInsets.all(80.0),
                        minScale: 0.5,
                        maxScale: 2.5,
                        child: Center(
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text('MAXILAR SUPERIOR', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal, letterSpacing: 2)),
                                _buildArcoDental(_dientesSuperiores, true),
                                const SizedBox(height: 100),
                                _buildArcoDental(_dientesInferiores, false),
                                const Text('MANDÍBULA INFERIOR', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal, letterSpacing: 2)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}