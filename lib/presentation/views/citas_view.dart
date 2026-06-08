import 'package:flutter/material.dart';
import '../viewmodels/cita_viewmodel.dart';
import '../widgets/gemini_bot_widget.dart';

class CitasView extends StatefulWidget {
  const CitasView({super.key});

  @override
  State<CitasView> createState() => _CitasViewState();
}

class _CitasViewState extends State<CitasView> {
  final CitaViewModel _viewModel = CitaViewModel();

  @override
  void initState() {
    super.initState();
    _viewModel.cargarCitas();
    // Enganchamos el listener para que redibuje al instante al mutar datos
    _viewModel.addListener(() { if (mounted) setState(() {}); });
  }

  void _moderar(dynamic cita, String nuevoEstado, String msg) async {
    final exito = await _viewModel.cambiarEstadoCita(cita, nuevoEstado);
    if (!exito && _viewModel.error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_viewModel.error!), backgroundColor: Colors.red));
    } else if (exito && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.blue));
    }
  }

  void _abrirDialogoEditar(dynamic cita) {
    final TextEditingController fCtrl = TextEditingController(text: cita['fecha']);
    final TextEditingController hCtrl = TextEditingController(text: cita['hora']);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modificar Cita (Admin)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: fCtrl,
              decoration: const InputDecoration(labelText: 'Nueva Fecha (YYYY-MM-DD)', prefixIcon: Icon(Icons.calendar_today)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hCtrl,
              decoration: const InputDecoration(labelText: 'Nueva Hora (HH:MM)', prefixIcon: Icon(Icons.access_time)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _viewModel.editarHorarioDentista(cita['id_cita'].toString(), fCtrl.text, hCtrl.text);
            },
            child: const Text('Guardar'),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Control de Citas'),
          backgroundColor: Colors.blueAccent,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.pending_actions), text: 'Pendientes'),
              Tab(icon: Icon(Icons.check_circle_outline), text: 'Programadas'),
              Tab(icon: Icon(Icons.cancel_outlined), text: 'Canceladas'),
            ],
          ),
        ),
        body: _viewModel.isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildListaFiltrada('Pendiente'),
                  _buildListaFiltrada('Programada'),
                  _buildListaFiltrada('Cancelada'),
                ],
              ),
              floatingActionButton: const GeminiBotWidget(isDentist: true),
      ),
    );
  }

  Widget _buildListaFiltrada(String estadoFiltrar) {
    final citasFiltradas = _viewModel.citas.where((c) => c['estado'] == estadoFiltrar).toList();

    if (citasFiltradas.isEmpty) {
      return Center(child: Text('No hay citas en este estado.', style: const TextStyle(color: Colors.grey)));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: citasFiltradas.length,
      itemBuilder: (context, index) {
        final cita = citasFiltradas[index];
        final nombre = (cita['paciente'] != null && cita['paciente']['usuario'] != null)
            ? cita['paciente']['usuario']['nombre'] : 'Anónimo';

        return Card(
          elevation: 3,
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('📅 ${cita['fecha']} | ⏰ ${cita['hora']}\n🩺 ${cita['motivo']}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (estadoFiltrar == 'Pendiente') ...[
                  IconButton(icon: const Icon(Icons.check, color: Colors.green), onPressed: () => _moderar(cita, 'Programada', 'Cita autorizada')),
                  IconButton(icon: const Icon(Icons.close, color: Colors.red), onPressed: () => _moderar(cita, 'Cancelada', 'Cita rechazada')),
                ],
                if (estadoFiltrar != 'Pendiente') 
                  IconButton(
                    icon: const Icon(Icons.replay, color: Colors.orange),
                    tooltip: 'Regresar a Pendiente (Reactivar)',
                    onPressed: () => _moderar(cita, 'Pendiente', 'Cita enviada de vuelta a revisión'),
                  ),
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.blue),
                  onPressed: () => _abrirDialogoEditar(cita),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}