import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:io' show Platform;

import '../cubit/gps_fusion_cubit.dart';

class GpsFusionScreen extends StatefulWidget {
  const GpsFusionScreen({super.key});

  @override
  State<GpsFusionScreen> createState() => _GpsFusionScreenState();
}

class _GpsFusionScreenState extends State<GpsFusionScreen> {
  final MapController _mapController = MapController();

  @override
  Widget build(BuildContext context) {
    return BlocListener<GpsFusionCubit, GpsFusionState>(
      listenWhen: (previous, current) {
        // Move camera if position changed or show a snackbar if requested
        if (previous.fusedPosition != current.fusedPosition &&
            current.fusedPosition != null) {
          _mapController.move(
            LatLng(
              current.fusedPosition!.latitude,
              current.fusedPosition!.longitude,
            ),
            18.0,
          );
        }
        return previous.snackBarMessage != current.snackBarMessage &&
            current.snackBarMessage != null;
      },
      listener: (context, state) {
        if (state.snackBarMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.snackBarMessage!),
              backgroundColor: state.isErrorMessage ? Colors.red : Colors.green,
            ),
          );
          context.read<GpsFusionCubit>().clearMessage(); // Reset message flag
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Sensor Fusion GPS')),
        body: BlocBuilder<GpsFusionCubit, GpsFusionState>(
          builder: (context, state) {
            return Column(
              children: [
                Expanded(flex: 2, child: _buildArView(state)),
                Expanded(
                  flex: 3,
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: state.fusedPosition != null
                              ? LatLng(
                                  state.fusedPosition!.latitude,
                                  state.fusedPosition!.longitude,
                                )
                              : const LatLng(0, 0),
                          initialZoom: 18.0,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          ),
                          if (state.pathHistory.isNotEmpty)
                            PolylineLayer(
                              polylines: [
                                Polyline(
                                  points: state.pathHistory,
                                  strokeWidth: 4.0,
                                  color: Colors.blue,
                                ),
                              ],
                            ),
                          if (state.fusedPosition != null)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(
                                    state.fusedPosition!.latitude,
                                    state.fusedPosition!.longitude,
                                  ),
                                  width: 20,
                                  height: 20,
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      Positioned(
                        top: 10,
                        left: 10,
                        right: 10,
                        child: _buildStatusCard(state),
                      ),
                      Positioned(
                        bottom: 20,
                        left: 20,
                        right: 20,
                        child: _buildTrustSlider(context, state),
                      ),
                      Positioned(
                        bottom: 100,
                        right: 20,
                        child: FloatingActionButton(
                          onPressed: state.isRefining
                              ? null
                              : () => context
                                    .read<GpsFusionCubit>()
                                    .refineWithVps(),
                          child: state.isRefining
                              ? const CircularProgressIndicator(
                                  color: Colors.white,
                                )
                              : const Icon(Icons.travel_explore),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildArView(GpsFusionState state) {
    if (!state.permissionsGranted) {
      return const Center(child: Text("Waiting for permissions..."));
    }
    if (Platform.isAndroid) return const AndroidView(viewType: 'arcore_view');
    if (Platform.isIOS) return const UiKitView(viewType: 'arkit_view');
    return const Center(child: Text("AR not supported on this platform"));
  }

  Widget _buildStatusCard(GpsFusionState state) {
    return Card(
      color: state.isReady ? Colors.green.shade100 : Colors.orange.shade100,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            Icon(state.isReady ? Icons.check_circle : Icons.hourglass_top),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                state.arStatus,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrustSlider(BuildContext context, GpsFusionState state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            const Text(
              "Fusion Balance",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Slider(
              value: state.arTrustLevel,
              min: 0.0,
              max: 1.0,
              divisions: 10,
              label: state.arTrustLevel.toStringAsFixed(1),
              onChanged: (value) =>
                  context.read<GpsFusionCubit>().setTrustLevel(value),
            ),
          ],
        ),
      ),
    );
  }
}
