import 'package:flutter/material.dart';
import '../viewmodels/paciente_viewmodel.dart';

class PacientesView extends StatefulWidget {
  const PacientesView({super.key});

  @override
  State<PacientesView> createState() => _PacientesViewState();
}

class _PacientesViewState extends State<PacientesView> {
  final PacienteViewModel viewModel = PacienteViewModel();

  @override
  void initState() {
    super.initState();
    viewModel.cargarPacientes();
    viewModel.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    viewModel.dispose();
    super.dispose();
  }

  void mostrarDialogoEditar(dynamic paciente) {
    final telefonoEditar = TextEditingController(text: paciente['telefono']);
    final edadEditar = TextEditingController(text: paciente['edad']?.toString() ?? '');
    final direccionEditar = TextEditingController(text: paciente['direccion']);
    final alergiaEditar = TextEditingController(text: paciente['alergia']);
    final contactoEditar = TextEditingController(text: paciente['contacto_emergencia']);
    
    String sexoEditar = paciente['sexo'] ?? 'Femenino';
    
    // Obtenemos el nombre desde la relación con la tabla usuario
    final nombrePaciente = paciente['usuario'] != null ? paciente['usuario']['nombre'] : 'Sin nombre';

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Editar: $nombrePaciente'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: telefonoEditar,
                  decoration: const InputDecoration(labelText: 'Teléfono'),
                ),
                TextField(
                  controller: edadEditar,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Edad'),
                ),
                TextField(
                  controller: direccionEditar,
                  decoration: const InputDecoration(labelText: 'Dirección'),
                ),
                TextField(
                  controller: alergiaEditar,
                  decoration: const InputDecoration(labelText: 'Alergia'),
                ),
                TextField(
                  controller: contactoEditar,
                  decoration: const InputDecoration(labelText: 'Contacto emergencia'),
                ),
                DropdownButtonFormField<String>(
                  value: sexoEditar,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sexo'),
                  items: const [
                    DropdownMenuItem(value: 'Femenino', child: Text('Femenino')),
                    DropdownMenuItem(value: 'Masculino', child: Text('Masculino')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      sexoEditar = value;
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () async {
                await viewModel.editarPaciente(
                  idPaciente: paciente['id_paciente'],
                  telefono: telefonoEditar.text,
                  edad: int.tryParse(edadEditar.text) ?? 0,
                  sexo: sexoEditar,
                  direccion: direccionEditar.text,
                  alergia: alergiaEditar.text,
                  contactoEmergencia: contactoEditar.text,
                  estado: paciente['estado'] ?? 'Activo',
                );
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Guardar Cambios'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Directorio de Pacientes'),
      ),
      body: FutureBuilder(
        future: viewModel.cargarPacientes(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && viewModel.pacientes.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (viewModel.pacientes.isEmpty) {
            return const Center(child: Text('No hay pacientes registrados en el sistema.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: viewModel.pacientes.length,
            itemBuilder: (context, index) {
              final paciente = viewModel.pacientes[index];
              final nombre = paciente['usuario'] != null ? paciente['usuario']['nombre'] : 'Desconocido';

              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.person),
                  ),
                  title: Text(
                    nombre,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'Tel: ${paciente['telefono'] ?? 'N/A'} | Edad: ${paciente['edad'] ?? 'N/A'}\n'
                    'Alergias: ${paciente['alergia'] ?? 'Ninguna'}',
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => mostrarDialogoEditar(paciente),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () async {
                          final confirmar = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Eliminar Paciente'),
                              content: Text('¿Estás seguro de eliminar a $nombre?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context, false),
                                  child: const Text('Cancelar'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
                                ),
                              ],
                            ),
                          );

                          if (confirmar == true) {
                            await viewModel.borrarPaciente(paciente['id_paciente']);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}