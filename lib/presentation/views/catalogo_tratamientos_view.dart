import 'package:flutter/material.dart';
import '../viewmodels/finanzas_viewmodel.dart';

class CatalogoTratamientosView extends StatefulWidget {
  const CatalogoTratamientosView({super.key});

  @override
  State<CatalogoTratamientosView> createState() => _CatalogoTratamientosViewState();
}

class _CatalogoTratamientosViewState extends State<CatalogoTratamientosView> {
  final FinanzasViewModel _viewModel = FinanzasViewModel();

  @override
  void initState() {
    super.initState();
    // Hacemos fetch al catálogo de la base de datos al abrir la pantalla
    _viewModel.cargarTratamientos().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catálogo de Tratamientos'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _construirCuerpo(),
    );
  }

  Widget _construirCuerpo() {
    if (_viewModel.error != null) {
      return Center(
        child: Text(
          'Error de conexión: ${_viewModel.error}',
          style: const TextStyle(color: Colors.red),
        ),
      );
    }

    if (_viewModel.tratamientos.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Colors.teal));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16.0),
      itemCount: _viewModel.tratamientos.length,
      itemBuilder: (context, index) {
        final tratamiento = _viewModel.tratamientos[index];
        return Card(
          elevation: 3,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.teal,
              child: Icon(Icons.medical_services, color: Colors.white),
            ),
            title: Text(
              tratamiento['nombre'],
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            trailing: Text(
              '\$${tratamiento['precio']}',
              style: const TextStyle(
                color: Colors.green,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }
}