import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart'; // <-- IMPORT CRÍTICO
import '../viewmodels/finanzas_viewmodel.dart';
import '../viewmodels/paciente_viewmodel.dart';

class FinanzasView extends StatefulWidget {
  const FinanzasView({super.key});

  @override
  State<FinanzasView> createState() => _FinanzasViewState();
}

class _FinanzasViewState extends State<FinanzasView> {
  final PacienteViewModel _pacienteVM = PacienteViewModel();
  final FinanzasViewModel _finanzasVM = FinanzasViewModel();

  String? _idPacienteSeleccionado;
  String _metodoPagoSeleccionado = 'Efectivo';
  String _estadoPagoSeleccionado = 'Pagado';
  
  final List<Map<String, dynamic>> _carrito = [];
  final TextEditingController _nombreCustomController = TextEditingController();
  final TextEditingController _precioCustomController = TextEditingController();

  double get _montoTotal {
    return _carrito.fold(0.0, (sum, item) => sum + item['precio']);
  }

  @override
  void initState() {
    super.initState();
    _pacienteVM.cargarPacientes().then((_) { if (mounted) setState(() {}); });
    _finanzasVM.cargarTratamientos().then((_) { if (mounted) setState(() {}); });
    _finanzasVM.cargarHistorialPagos();
    _finanzasVM.addListener(() { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    _pacienteVM.dispose();
    _finanzasVM.dispose();
    _nombreCustomController.dispose();
    _precioCustomController.dispose();
    super.dispose();
  }

  void _agregarPersonalizadoAlCarrito() {
    if (_nombreCustomController.text.isEmpty || _precioCustomController.text.isEmpty) return;
    final double precio = double.tryParse(_precioCustomController.text) ?? 0.0;
    setState(() {
      _carrito.add({'nombre': _nombreCustomController.text, 'precio': precio});
      _nombreCustomController.clear();
      _precioCustomController.clear();
    });
    FocusScope.of(context).unfocus();
  }

  // ==========================================
  // LÓGICA DE COBRO CON FIREWALL DE SEGURIDAD
  // ==========================================
  Future<void> _ejecutarCobro() async {
    if (_idPacienteSeleccionado == null || _carrito.isEmpty) return;

    if (_metodoPagoSeleccionado == 'Tarjeta') {
      try {
        // 🛠️ BUG FIX: Usamos where().toList() para evitar el crasheo de tipo estricto de firstWhere
        final listaPacientes = _pacienteVM.pacientes.where(
          (p) => p['id_paciente'].toString() == _idPacienteSeleccionado,
        ).toList();

        // Si la lista está vacía, es que no encontró al paciente
        if (listaPacientes.isEmpty) return;

        final pacienteData = listaPacientes.first;

        final idUsuarioPaciente = pacienteData['id_usuario'] ?? 
                                 (pacienteData['usuario'] != null ? pacienteData['usuario']['id'] : null);

        if (idUsuarioPaciente == null) {
          if (!mounted) return; 
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('❌ Error Crítico: No se detectó credencial de usuario vinculada a este expediente.'), backgroundColor: Colors.red),
          );
          return;
        }

        // Escaneo a la base de datos de Supabase
        final responseTarjetas = await Supabase.instance.client
            .from('tarjeta_paciente')
            .select()
            .eq('id_usuario', idUsuarioPaciente);

        if (!mounted) return; // Escudo del contexto

        // PARRY: Validamos si la lista de tarjetas devuelta está vacía
        if (responseTarjetas.isEmpty) {
          // 🎉 ESTE ES EL MENSAJE BONITO QUE SALDRÁ AHORA
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(Icons.credit_card_off, color: Colors.orange, size: 48),
              title: const Text('Sin Método de Pago', style: TextStyle(fontWeight: FontWeight.bold)),
              content: const Text('Este usuario no cuenta con una tarjeta registrada en su billetera digital. Por favor, pida al paciente que agregue una tarjeta desde su aplicación antes de cobrar por este medio.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context), 
                  child: const Text('Entendido', style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold))
                ),
              ],
            ),
          );
          return; // Cancelamos el flujo de cobro
        }
      } catch (e) {
        if (!mounted) return; 
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error en el Firewall de pagos: $e'), backgroundColor: Colors.red),
        );
        return;
      }
    }

    final String conceptoUnido = jsonEncode(_carrito);

    final exito = await _finanzasVM.procesarCobro(
      idPaciente: _idPacienteSeleccionado!,
      concepto: conceptoUnido,
      monto: _montoTotal,
      estado: _estadoPagoSeleccionado,
      metodoPago: _metodoPagoSeleccionado,
    );

    if (!mounted) return;

    if (exito) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('¡Cobro registrado con $_metodoPagoSeleccionado!'), backgroundColor: Colors.green),
      );
      setState(() {
        _carrito.clear();
        _estadoPagoSeleccionado = 'Pagado';
        _metodoPagoSeleccionado = 'Efectivo';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Finanzas y Cobros'),
          backgroundColor: Colors.green,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.point_of_sale), text: 'Nuevo Cobro'),
              Tab(icon: Icon(Icons.receipt_long), text: 'Registro de Pagos'),
              Tab(icon: Icon(Icons.analytics), text: 'Ganancias'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildTabNuevoCobro(),
            _buildTabHistorial(),
            _buildTabGanancias(),
          ],
        ),
      ),
    );
  }

  Widget _buildTabNuevoCobro() {
    final opcionesEstado = _metodoPagoSeleccionado == 'Efectivo'
        ? ['Pagado', 'Sin pagar']
        : ['Pagado', 'Sin pagar', 'Pagado a meses'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('1. Paciente', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.person)),
            value: _idPacienteSeleccionado,
            items: _pacienteVM.pacientes.map((paciente) {
              final nombre = paciente['usuario'] != null ? paciente['usuario']['nombre'] : 'Desconocido';
              return DropdownMenuItem<String>(value: paciente['id_paciente'].toString(), child: Text(nombre));
            }).toList(),
            onChanged: (val) => setState(() => _idPacienteSeleccionado = val),
          ),
          const SizedBox(height: 24),

          const Text('2. Catálogo Base', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: _finanzasVM.tratamientos.map((t) {
              final isSelected = _carrito.any((item) => item['nombre'] == t['nombre']);
              return FilterChip(
                label: Text('${t['nombre']} (\$${t['precio']})'),
                selected: isSelected,
                selectedColor: Colors.green.shade100,
                checkmarkColor: Colors.green,
                onSelected: (bool selected) {
                  setState(() {
                    if (selected) {
                      _carrito.add({'nombre': t['nombre'], 'precio': (t['precio'] as num).toDouble()});
                    } else {
                      _carrito.removeWhere((item) => item['nombre'] == t['nombre']);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8)),
            child: Row(
              children: [
                Expanded(flex: 2, child: TextField(controller: _nombreCustomController, decoration: const InputDecoration(labelText: 'Otro Tratamiento', isDense: true))),
                const SizedBox(width: 8),
                Expanded(flex: 1, child: TextField(controller: _precioCustomController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Precio \$', isDense: true))),
                IconButton(icon: const Icon(Icons.add_circle, color: Colors.blue, size: 32), onPressed: _agregarPersonalizadoAlCarrito),
              ],
            ),
          ),
          
          if (_carrito.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
              child: Wrap(
                spacing: 8,
                children: _carrito.map((item) => InputChip(label: Text(item['nombre']), onDeleted: () => setState(() => _carrito.remove(item)))).toList(),
              ),
            ),
          ],
          const SizedBox(height: 24),

          const Text('3. Método de Pago', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.credit_card)),
            value: _metodoPagoSeleccionado,
            items: ['Efectivo', 'Tarjeta'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
            onChanged: (val) {
              setState(() {
                _metodoPagoSeleccionado = val!;
                if (_metodoPagoSeleccionado == 'Efectivo' && _estadoPagoSeleccionado == 'Pagado a meses') {
                  _estadoPagoSeleccionado = 'Pagado';
                }
              });
            },
          ),
          const SizedBox(height: 24),

          const Text('4. Estado del Cobro', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.rule)),
            value: _estadoPagoSeleccionado,
            items: opcionesEstado.map((estado) => DropdownMenuItem(value: estado, child: Text(estado))).toList(),
            onChanged: (val) => setState(() => _estadoPagoSeleccionado = val!),
          ),
          const SizedBox(height: 32),

          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), backgroundColor: Colors.green, foregroundColor: Colors.white),
            onPressed: _finanzasVM.isLoading ? null : _ejecutarCobro,
            icon: const Icon(Icons.point_of_sale),
            label: Text('Cobrar TOTAL: \$${_montoTotal.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildTabHistorial() {
    if (_finanzasVM.isLoading && _finanzasVM.historialPagos.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_finanzasVM.historialPagos.isEmpty) return const Center(child: Text('No hay registros de pagos aún.'));

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _finanzasVM.historialPagos.length,
      itemBuilder: (context, index) {
        final pago = _finanzasVM.historialPagos[index];
        final id = pago['id_pago'].toString();
        
        final nombrePaciente = (pago['paciente'] != null && pago['paciente']['usuario'] != null) 
            ? pago['paciente']['usuario']['nombre'] 
            : 'Paciente Anónimo';
            
        final estado = pago['estado'];
        final metodo = pago['metodo_pago'] ?? 'No esp.';
        
        return Card(
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text(nombrePaciente, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('Concepto: ${pago['concepto'].toString().startsWith('[') ? "Combo de Tratamientos 🛒" : (pago['concepto'] ?? 'N/A')}\nVia: $metodo | Estado: $estado'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('\$${pago['monto']}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: estado == 'Pagado' ? Colors.green : Colors.orange)),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (nuevoEstado) => _finanzasVM.actualizarEstadoPago(id, nuevoEstado),
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'Pagado', child: Text('Marcar como Pagado')),
                    const PopupMenuItem(value: 'Pagado a meses', child: Text('Marcar como Pagado a meses')),
                    const PopupMenuItem(value: 'Sin pagar', child: Text('Marcar como Sin pagar')),
                  ],
                )
              ],
            ),
          ),
        );
      },
    );
  }

  // =======================================================
  // 📈 DASHBOARD DE GANANCIAS (VERSIÓN BALANCEADA)
  // =======================================================
  Widget _buildTabGanancias() {
    if (_finanzasVM.isLoading && _finanzasVM.historialPagos.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Colors.green));
    }

    final totalNeto = _finanzasVM.totalGananciasNetas;
    final totalEfectivo = _finanzasVM.totalGananciasEfectivo;
    final totalTarjeta = _finanzasVM.totalGananciasTarjeta;
    final totalMeses = _finanzasVM.totalAMeses;
    final totalDeuda = _finanzasVM.totalCuentasPorCobrar;
    
    // EXTRACCION DE VARIABLES DE MONETIZACIÓN
    final comisionesApp = _finanzasVM.totalComisionesApp;
    final gananciasLimpiasDentista = _finanzasVM.gananciasDentistaLimpias;
    
    final totalFacturado = totalNeto + totalMeses + totalDeuda;
    final ratioCobro = totalFacturado > 0 ? (totalNeto / totalFacturado) : 1.0;

    final ingresosRecientes = _finanzasVM.historialPagos
        .where((p) => p['estado'] == 'Pagado')
        .take(3)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Resumen Financiero', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),

          // --- TARJETA 1: GANANCIAS NETAS ---
          Card(
            color: Colors.green.shade600,
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Row(
                    children: [
                      const CircleAvatar(backgroundColor: Colors.white24, radius: 24, child: Icon(Icons.attach_money, color: Colors.white, size: 30)),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Facturación Bruta (Caja + Banco)', style: TextStyle(color: Colors.white70, fontSize: 13)),
                          Text('\$${totalNeto.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                        ],
                      )
                    ],
                  ),
                  const Divider(color: Colors.white30, height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Row(children: [const Icon(Icons.money, color: Colors.white70, size: 16), const SizedBox(width: 4), Text('Efectivo: \$${totalEfectivo.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
                      Row(children: [const Icon(Icons.credit_card, color: Colors.white70, size: 16), const SizedBox(width: 4), Text('Tarjeta: \$${totalTarjeta.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
                    ],
                  )
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          // --- TARJETA 2: MÓDULO DE MONETIZACIÓN (REQUISITO PROFE) ---
          Card(
            color: Colors.amber.shade700, 
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Row(
                    children: [
                      const CircleAvatar(backgroundColor: Colors.white24, radius: 22, child: Icon(Icons.storefront, color: Colors.white, size: 24)),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Comisiones de la App (2.5%)', style: TextStyle(color: Colors.white70, fontSize: 13)),
                          Text('\$${comisionesApp.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                        ],
                      )
                    ],
                  ),
                  const Divider(color: Colors.white24, height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Ganancia Limpia Dental:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      Text('\$${gananciasLimpiasDentista.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'monospace')),
                    ],
                  )
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          // --- TARJETA 3: PAGOS A MESES (LIMBO) ---
          Card(
            color: Colors.indigo.shade600,
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  const CircleAvatar(backgroundColor: Colors.white24, radius: 22, child: Icon(Icons.hourglass_bottom, color: Colors.white, size: 24)),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Dinero en Plazos (A Meses)', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      Text('\$${totalMeses.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                    ],
                  )
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          // --- TARJETA 4: DEUDAS PENDIENTES ---
          Card(
            color: Colors.orange.shade800,
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  const CircleAvatar(backgroundColor: Colors.white24, radius: 22, child: Icon(Icons.money_off, color: Colors.white, size: 24)),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Cuentas por Cobrar (Deuda)', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      Text('\$${totalDeuda.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                    ],
                  )
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // --- SECCIÓN: SALUD FINANCIERA ---
          const Text('Efectividad de Recaudación', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Liquidez actual:', style: TextStyle(color: Colors.grey.shade700)),
                    Text('${(ratioCobro * 100).toStringAsFixed(1)}%', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: ratioCobro,
                  backgroundColor: Colors.grey.shade300,
                  color: Colors.green.shade600,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(5),
                ),
                const SizedBox(height: 8),
                Text('Proporción del oro cobrado por completo vs el oro retenido a meses o en deuda.', style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic), textAlign: TextAlign.center)
              ],
            ),
          ),
          const SizedBox(height: 24),

          // --- SECCIÓN: FEED DE ÚLTIMOS INGRESOS ---
          const Text('Últimos Cobros Liquidados', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 10),
          if (ingresosRecientes.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: Text('No hay ingresos en este periodo.', style: TextStyle(color: Colors.grey))))
          else
            ...ingresosRecientes.map((p) {
              final paciente = (p['paciente'] != null && p['paciente']['usuario'] != null)
                  ? p['paciente']['usuario']['nombre'] : 'Anónimo';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey.shade200), borderRadius: BorderRadius.circular(8)),
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.arrow_upward, color: Colors.green),
                  title: Text(paciente, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text("${p['fecha'].toString().split('T')[0]} - Vía: ${p['metodo_pago']}"),
                  trailing: Text('+\$${p['monto']}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
              );
            }).toList(),
        ],
      ),
    );
  }
}