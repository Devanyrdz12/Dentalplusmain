import 'package:flutter/material.dart';
import 'dart:convert'; // <- LIBRERÍA CRÍTICA PARA LEER EL NUEVO FORMATO
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../viewmodels/facturas_paciente_viewmodel.dart';
import '../../services/auth_service.dart';

class FacturasPacienteView extends StatefulWidget {
  const FacturasPacienteView({super.key});

  @override
  State<FacturasPacienteView> createState() => _FacturasPacienteViewState();
}

class _FacturasPacienteViewState extends State<FacturasPacienteView> {
  // --- Estados de Facturas (PDF) ---
  final FacturasPacienteViewModel _viewModel = FacturasPacienteViewModel();
  bool _isGeneratingPdf = false;

  // --- Estados de Tarjetas ---
  final _supabase = Supabase.instance.client;
  List<dynamic> _tarjetas = [];
  bool _isLoadingTarjetas = true;
  
  final TextEditingController _titularController = TextEditingController();
  final TextEditingController _numeroController = TextEditingController();
  final TextEditingController _mesController = TextEditingController();
  final TextEditingController _anioController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final idUsuario = context.read<AuthService>().currentUser?.id;
    if (idUsuario != null) {
      _viewModel.cargarFacturas(idUsuario).then((_) {
        if (mounted) setState(() {});
      });
    }
    _cargarTarjetas();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _titularController.dispose();
    _numeroController.dispose();
    _mesController.dispose();
    _anioController.dispose();
    super.dispose();
  }

  // ==========================================
  // MECÁNICAS DE TARJETAS
  // ==========================================
  Future<void> _cargarTarjetas() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user != null) {
        final res = await _supabase.from('tarjeta_paciente').select().eq('id_usuario', user.id);
        if (mounted) setState(() { _tarjetas = res; _isLoadingTarjetas = false; });
      }
    } catch (e) {
      if (mounted) setState(() { _isLoadingTarjetas = false; });
    }
  }

  Future<void> _agregarTarjeta() async {
    if (_numeroController.text.length < 16 || _titularController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ingresa una tarjeta válida de 16 dígitos.')));
      return;
    }

    final user = _supabase.auth.currentUser;
    if (user == null) return;

    final ultimosDigitos = _numeroController.text.substring(_numeroController.text.length - 4);
    final numeroSeguro = "**** **** **** $ultimosDigitos";

    await _supabase.from('tarjeta_paciente').insert({
      'id_usuario': user.id,
      'titular': _titularController.text,
      'numero_enmascarado': numeroSeguro,
      'mes_expira': _mesController.text.padLeft(2, '0'),
      'anio_expira': _anioController.text,
    });

    _titularController.clear();
    _numeroController.clear();
    _mesController.clear();
    _anioController.clear();
    
    Navigator.pop(context);
    setState(() => _isLoadingTarjetas = true);
    _cargarTarjetas();
  }

  void _abrirFormularioTarjeta() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Añadir Método de Pago Seguro', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.green)),
            const SizedBox(height: 16),
            TextField(controller: _titularController, decoration: const InputDecoration(labelText: 'Nombre del Titular', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _numeroController, keyboardType: TextInputType.number, maxLength: 16, decoration: const InputDecoration(labelText: 'Número de Tarjeta', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: TextField(controller: _mesController, keyboardType: TextInputType.number, maxLength: 2, decoration: const InputDecoration(labelText: 'Mes (MM)', border: OutlineInputBorder()))),
                const SizedBox(width: 16),
                Expanded(child: TextField(controller: _anioController, keyboardType: TextInputType.number, maxLength: 2, decoration: const InputDecoration(labelText: 'Año (AA)', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _agregarTarjeta,
              child: const Text('Guardar Tarjeta'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // MOTOR DE PDF (FACTURAS ITEMIZADAS)
  // ==========================================
  Future<void> _descargarPDF(dynamic pago) async {
    if (_isGeneratingPdf) return;
    setState(() => _isGeneratingPdf = true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Invocando motor de impresión corporativo...'), duration: Duration(milliseconds: 700)),
    );

    try {
      final pdf = pw.Document();
      DateTime fecha = DateTime.parse(pago['fecha']);
      String fechaStr = "${fecha.day}/${fecha.month}/${fecha.year}";

      // --- LOGICA DE PARSEO DE INVENTARIO ---
      List<dynamic> itemsFactura = [];
      bool formatoDetallado = false;
      try {
        // Intentamos leer el carrito JSON que el dentista guardó
        itemsFactura = jsonDecode(pago['concepto'] ?? '[]');
        formatoDetallado = true;
      } catch (e) {
        // Si falla, significa que es un cobro viejo que solo tiene texto plano
        formatoDetallado = false;
      }

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            return pw.Container(
              padding: const pw.EdgeInsets.all(30),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // CABECERA
                  pw.Center(child: pw.Text('DENTALPLUS', style: pw.TextStyle(fontSize: 28, color: PdfColors.teal, fontWeight: pw.FontWeight.bold))),
                  pw.SizedBox(height: 5),
                  pw.Center(child: pw.Text('Factura Detallada de Servicios', style: const pw.TextStyle(fontSize: 14))),
                  pw.SizedBox(height: 20),
                  pw.Divider(thickness: 1.5, color: PdfColors.teal300),
                  pw.SizedBox(height: 20),
                  
                  // INFORMACIÓN DE LA TRANSACCIÓN (A dos columnas)
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Facturar a:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text(_viewModel.nombrePaciente, style: const pw.TextStyle(fontSize: 14)),
                        ]
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text('ID Transacción: #${pago['id_pago']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                          pw.Text('Fecha: $fechaStr'),
                          pw.Text('Método: ${pago['metodo_pago'] ?? 'No especificado'}'),
                          pw.Text('Estado: ${pago['estado'] ?? 'Registrado'}'),
                        ]
                      ),
                    ]
                  ),
                  
                  pw.SizedBox(height: 30),
                  pw.Text('Detalle de Tratamientos:', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 10),
                  
                  // LA NUEVA TABLA CORPORATIVA
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                    children: [
                      // Header
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: PdfColors.teal100),
                        children: [
                          pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Descripción del Procedimiento', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                          pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Precio', style: pw.TextStyle(fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.right)),
                        ]
                      ),
                      
                      // Filas del carrito (Si es formato nuevo)
                      if (formatoDetallado)
                        ...itemsFactura.map((item) => pw.TableRow(
                          children: [
                            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(item['nombre'].toString())),
                            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('\$${item['precio']}', textAlign: pw.TextAlign.right)),
                          ]
                        )).toList()
                      else
                        // Fila de emergencia para cobros viejos
                        pw.TableRow(
                          children: [
                            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(pago['concepto'] ?? 'Atención Dental')),
                            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('\$${pago['monto']}', textAlign: pw.TextAlign.right)),
                          ]
                        )
                    ]
                  ),
                  
                  pw.SizedBox(height: 20),
                  pw.Divider(thickness: 1, color: PdfColors.grey300),
                  pw.SizedBox(height: 10),
                  
                  // SECCIÓN DE TOTALES A LA DERECHA
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.end,
                    children: [
                      pw.Text('TOTAL PAGADO: ', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                      pw.Text('\$${pago['monto']}', style: pw.TextStyle(fontSize: 20, color: PdfColors.green, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                  
                  pw.Spacer(),
                  pw.Center(child: pw.Text('Gracias por confiar tu sonrisa en nosotros.', style: pw.TextStyle(fontStyle: pw.FontStyle.italic, color: PdfColors.grey600, fontSize: 10))),
                ],
              ),
            );
          },
        ),
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
        name: 'Factura_DentalPlus_${pago['id_pago']}.pdf',
      ).timeout(const Duration(seconds: 8), onTimeout: () {
        throw 'La ventana de impresión tardó demasiado en responder.';
      });

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error gráfico: $e'), backgroundColor: Colors.red, duration: const Duration(seconds: 5)),
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingPdf = false);
    }
  }

  // ==========================================
  // RENDERIZADO DEL HUD DE BILLETERA
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mi Billetera'),
          backgroundColor: Colors.green,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.receipt_long), text: 'Mis Facturas'),
              Tab(icon: Icon(Icons.credit_card), text: 'Métodos de Pago'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildTabFacturas(),
            _buildTabTarjetas(),
          ],
        ),
      ),
    );
  }

  Widget _buildTabFacturas() {
    if (_viewModel.isLoading) return const Center(child: CircularProgressIndicator(color: Colors.green));
    if (_viewModel.error != null) return Center(child: Text(_viewModel.error!, style: const TextStyle(color: Colors.red)));
    if (_viewModel.pagos.isEmpty) return const Center(child: Text('Aún no tienes facturas registradas.', style: TextStyle(fontSize: 16)));

    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.all(16.0),
          itemCount: _viewModel.pagos.length,
          itemBuilder: (context, index) {
            final pago = _viewModel.pagos[index];
            DateTime fecha = DateTime.parse(pago['fecha']);
            return Card(
              elevation: 3,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const Icon(Icons.receipt, color: Colors.green, size: 36),
                title: Text('Monto: \$${pago['monto']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                subtitle: Text('Fecha: ${fecha.day}/${fecha.month}/${fecha.year}\nEstado: ${pago['estado']}'),
                trailing: IconButton(
                  tooltip: 'Descargar PDF',
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.redAccent),
                  onPressed: _isGeneratingPdf ? null : () => _descargarPDF(pago),
                ),
              ),
            );
          },
        ),
        if (_isGeneratingPdf) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(color: Colors.redAccent)),
      ],
    );
  }

  Widget _buildTabTarjetas() {
    return Scaffold(
      body: _isLoadingTarjetas
          ? const Center(child: CircularProgressIndicator(color: Colors.green))
          : _tarjetas.isEmpty
              ? const Center(child: Text('No tienes tarjetas vinculadas.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _tarjetas.length,
                  itemBuilder: (context, index) {
                    final t = _tarjetas[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [Colors.teal.shade700, Colors.green.shade800]),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Align(alignment: Alignment.topRight, child: Icon(Icons.credit_card, color: Colors.white, size: 32)),
                          const SizedBox(height: 10),
                          Text(t['numero_enmascarado'], style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 2, fontFamily: 'monospace')),
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('TITULAR', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                  Text(t['titular'].toString().toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('EXPIRA', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                  Text('${t['mes_expira']}/${t['anio_expira']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                ],
                              )
                            ],
                          )
                        ],
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        onPressed: _abrirFormularioTarjeta,
        icon: const Icon(Icons.add),
        label: const Text('Añadir Tarjeta'),
      ),
    );
  }
}