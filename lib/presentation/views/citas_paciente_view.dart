import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../viewmodels/cita_viewmodel.dart';
import '../viewmodels/solicitar_cita_viewmodel.dart';
import '../../services/auth_service.dart';
import '../widgets/gemini_bot_widget.dart';

class CitasPacienteView extends StatefulWidget {
  const CitasPacienteView({super.key});

  @override
  State<CitasPacienteView> createState() => _CitasPacienteViewState();
}

class _CitasPacienteViewState extends State<CitasPacienteView> {
  final CitaViewModel _citaVM = CitaViewModel();
  final SolicitarCitaViewModel _solicitarVM = SolicitarCitaViewModel();

  List<dynamic> _misCitas = [];
  bool _loadingCitas = true;

  // --- Estados del Formulario de Registro ---
  String? _idDentistaSeleccionado;
  final TextEditingController _fechaController = TextEditingController();
  final TextEditingController _horaController = TextEditingController();
  final List<String> _tratamientosSeleccionados = [];
  
  // --- Estados para el texto personalizado ---
  bool _mostrarCampoPersonalizado = false;
  final TextEditingController _motivoCustomController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
    _solicitarVM.cargarDatosIniciales().then((_) {
      if (mounted) setState(() {});
    });
  }
  
  @override
  void dispose() {
    _fechaController.dispose();
    _horaController.dispose();
    _motivoCustomController.dispose();
    super.dispose();
  }

  Future<void> _cargarHistorial() async {
    final idUsuario = context.read<AuthService>().currentUser?.id;
    if (idUsuario != null) {
      final res = await _citaVM.obtenerCitasPaciente(idUsuario);
      if (mounted) {
        setState(() {
          _misCitas = res;
          _loadingCitas = false;
        });
      }
    }
  }

  void _abrirDialogoReagendar(dynamic cita) {
    final TextEditingController fCtrl = TextEditingController(text: cita['fecha']);
    final TextEditingController hCtrl = TextEditingController(text: cita['hora']);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Solicitar Cambio de Horario'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: fCtrl,
              readOnly: true,
              decoration: const InputDecoration(labelText: 'Nueva Fecha', prefixIcon: Icon(Icons.calendar_today)),
              onTap: () async {
                DateTime? picked = await showDatePicker(
                  context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2101),
                );
                if (picked != null) {
                  fCtrl.text = "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hCtrl,
              readOnly: true,
              decoration: const InputDecoration(labelText: 'Nueva Hora', prefixIcon: Icon(Icons.access_time)),
              onTap: () async {
                TimeOfDay? picked = await showTimePicker(context: context, initialTime: TimeOfDay.now());
                if (picked != null && context.mounted) {
                  hCtrl.text = "${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}";
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _loadingCitas = true);
              await _citaVM.reagendarDesdePaciente(citaOriginal: cita, nuevaFecha: fCtrl.text, nuevaHora: hCtrl.text);
              await _cargarHistorial();
            },
            child: const Text('Enviar Solicitud'),
          )
        ],
      ),
    );
  }

  Future<void> _enviarSolicitudNueva(TabController tabController) async {
    if (_idDentistaSeleccionado == null || _fechaController.text.isEmpty || _horaController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor llena todos los campos obligatorios.')),
      );
      return;
    }

    final idUsuario = context.read<AuthService>().currentUser?.id;
    if (idUsuario == null) return;

    final exito = await _solicitarVM.agendarCita(
      idUsuarioPaciente: idUsuario,
      idDentista: _idDentistaSeleccionado!,
      fecha: _fechaController.text,
      hora: _horaController.text,
      tratamientosSeleccionados: _tratamientosSeleccionados,
      motivoPersonalizado: _mostrarCampoPersonalizado ? _motivoCustomController.text : null,
    );

    if (exito && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡Cita solicitada con éxito!'), backgroundColor: Colors.green),
      );
      
      // Reseteamos todo el formulario
      setState(() {
        _fechaController.clear();
        _horaController.clear();
        _motivoCustomController.clear();
        _tratamientosSeleccionados.clear();
        _idDentistaSeleccionado = null;
        _mostrarCampoPersonalizado = false;
        _loadingCitas = true;
      });

      FocusScope.of(context).unfocus(); // Bajamos el teclado por si acaso
      await _cargarHistorial();
      tabController.animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (BuildContext context) {
          final TabController tabController = DefaultTabController.of(context);
          return Scaffold(
            appBar: AppBar(
              title: const Text('Mi Agenda Dental'),
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              bottom: const TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Colors.white,
                tabs: [
                  Tab(icon: Icon(Icons.calendar_month), text: 'Mis Citas'),
                  Tab(icon: Icon(Icons.add_task), text: 'Agendar Nueva'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _buildTabMisCitas(),
                _buildTabAgendarNueva(tabController),
              ],
            ),
            floatingActionButton: const GeminiBotWidget(isDentist: false),
          );
        }
      ),
    );
  }

  Widget _buildTabMisCitas() {
    if (_loadingCitas) return const Center(child: CircularProgressIndicator(color: Colors.blue));
    if (_misCitas.isEmpty) return const Center(child: Text('No tienes registros de citas activos.', style: TextStyle(fontSize: 16)));

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _misCitas.length,
      itemBuilder: (context, index) {
        final cita = _misCitas[index];
        final estado = cita['estado'];
        final dr = cita['dentista'] != null ? cita['dentista']['usuario']['nombre'] : 'Dentista';

        return Card(
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text('Dr(a). $dr', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('📅 ${cita['fecha']} | ⏰ ${cita['hora']}\nEstado: $estado\n🩺 ${cita['motivo']}'),
            trailing: (estado == 'Pendiente' || estado == 'Programada')
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        tooltip: 'Solicitar Reagendar',
                        onPressed: () => _abrirDialogoReagendar(cita),
                      ),
                      IconButton(
                        icon: const Icon(Icons.cancel, color: Colors.red),
                        tooltip: 'Auto-Cancelar Cita',
                        onPressed: () async {
                          setState(() => _loadingCitas = true);
                          await _citaVM.cambiarEstadoCita(cita, 'Cancelada');
                          await _cargarHistorial();
                        },
                      ),
                    ],
                  )
                : null,
          ),
        );
      },
    );
  }

  Widget _buildTabAgendarNueva(TabController tabController) {
    if (_solicitarVM.isLoading && _solicitarVM.dentistas.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('1. ¿Quién te atenderá?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.person_outline)),
            hint: const Text('Selecciona a tu Dentista'),
            value: _idDentistaSeleccionado,
            items: _solicitarVM.dentistas.map((d) {
              final nombre = d['usuario'] != null ? d['usuario']['nombre'] : 'Dentista';
              return DropdownMenuItem<String>(value: d['id_dentista'].toString(), child: Text('Dr(a). $nombre'));
            }).toList(),
            onChanged: (val) => setState(() => _idDentistaSeleccionado = val),
          ),
          const SizedBox(height: 24),

          const Text('2. Elige Fecha y Hora', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _fechaController,
                  readOnly: true,
                  decoration: const InputDecoration(labelText: 'Fecha', border: OutlineInputBorder(), prefixIcon: Icon(Icons.calendar_today)),
                  onTap: () async {
                    DateTime? picked = await showDatePicker(
                      context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2101),
                    );
                    if (picked != null) {
                      _fechaController.text = "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
                    }
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: _horaController,
                  readOnly: true,
                  decoration: const InputDecoration(labelText: 'Hora', border: OutlineInputBorder(), prefixIcon: Icon(Icons.access_time)),
                  onTap: () async {
                    TimeOfDay? picked = await showTimePicker(context: context, initialTime: TimeOfDay.now());
                    if (picked != null && context.mounted) {
                      _horaController.text = "${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}";
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          const Text('3. ¿Qué necesitas revisarte?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: [
              // Los tratamientos que vienen de la base de datos
              ..._solicitarVM.tratamientos.map((t) {
                final nombre = t['nombre'] as String;
                final isSelected = _tratamientosSeleccionados.contains(nombre);
                return FilterChip(
                  label: Text(nombre),
                  selected: isSelected,
                  selectedColor: Colors.blue.shade100,
                  checkmarkColor: Colors.blue,
                  onSelected: (bool selected) {
                    setState(() {
                      if (selected) {
                        _tratamientosSeleccionados.add(nombre);
                      } else {
                        _tratamientosSeleccionados.remove(nombre);
                      }
                    });
                  },
                );
              }),
              
              // EL NUEVO CHIP DE CONSULTA LIBRE
              FilterChip(
                label: const Text('Consulta / Otro (Describir)', style: TextStyle(fontWeight: FontWeight.bold)),
                selected: _mostrarCampoPersonalizado,
                selectedColor: Colors.orange.shade100,
                checkmarkColor: Colors.orange.shade800,
                onSelected: (bool selected) {
                  setState(() {
                    _mostrarCampoPersonalizado = selected;
                    if (!selected) _motivoCustomController.clear(); // Limpiamos si se arrepiente
                  });
                },
              ),
            ],
          ),
          
          // ANIMACIÓN: Campo de texto que aparece mágicamente
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: _mostrarCampoPersonalizado ? 100 : 0,
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(), // Evita scroll dentro del contenedor animado
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  TextField(
                    controller: _motivoCustomController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Describe tus síntomas o lo que necesitas...',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.description, color: Colors.orange),
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 40),
          ElevatedButton(
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: Colors.blue, foregroundColor: Colors.white),
            onPressed: _solicitarVM.isLoading ? null : () => _enviarSolicitudNueva(tabController),
            child: _solicitarVM.isLoading 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                : const Text('Confirmar Cita', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}