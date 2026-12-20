import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../cubit/gps_fusion_cubit.dart';

class GpsFusionScreen extends StatefulWidget {
  const GpsFusionScreen({super.key});

  @override
  State<GpsFusionScreen> createState() => _GpsFusionScreenState();
}

class _GpsFusionScreenState extends State<GpsFusionScreen> {
  GoogleMapController? _mapController;

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<GpsFusionCubit, GpsFusionState>(
      listenWhen: (previous, current) {
        final positionChanged =
            previous.fusedPosition != current.fusedPosition &&
            current.fusedPosition != null;
        final messageChanged =
            previous.snackBarMessage != current.snackBarMessage &&
            current.snackBarMessage != null;
        return positionChanged || messageChanged;
      },
      listener: (context, state) {
        if (state.fusedPosition != null && _mapController != null) {
          _mapController!.moveCamera(
            CameraUpdate.newLatLng(
              LatLng(
                state.fusedPosition!.latitude,
                state.fusedPosition!.longitude,
              ),
            ),
          );
        }

        if (state.snackBarMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.snackBarMessage!),
              backgroundColor: state.isErrorMessage ? Colors.red : Colors.green,
            ),
          );
          context.read<GpsFusionCubit>().clearMessage();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sensor Fusion GPS'),
          actions: [
            BlocBuilder<GpsFusionCubit, GpsFusionState>(
              buildWhen: (prev, curr) =>
                  prev.isLogging != curr.isLogging ||
                  prev.loggedPointCount != curr.loggedPointCount,
              builder: (context, state) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: TextButton.icon(
                    onPressed: () =>
                        context.read<GpsFusionCubit>().toggleLogging(),
                    icon: Icon(
                      state.isLogging
                          ? Icons.stop_circle
                          : Icons.fiber_manual_record,
                      color: state.isLogging
                          ? Colors.red
                          : Colors.grey.shade700,
                    ),
                    label: Text(
                      state.isLogging
                          ? 'Stop (${state.loggedPointCount})'
                          : 'Log',
                      style: TextStyle(
                        color: state.isLogging ? Colors.red : null,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: BlocBuilder<GpsFusionCubit, GpsFusionState>(
          builder: (context, state) {
            final polylines = <Polyline>{
              if (state.pathHistory.isNotEmpty)
                Polyline(
                  polylineId: const PolylineId('fused_path'),
                  points: state.pathHistory,
                  width: 4,
                  color: Colors.blue,
                ),
            };

            final markers = <Marker>{
              if (state.fusedPosition != null)
                Marker(
                  markerId: const MarkerId('fused_position'),
                  position: LatLng(
                    state.fusedPosition!.latitude,
                    state.fusedPosition!.longitude,
                  ),
                  icon: BitmapDescriptor.defaultMarker,
                ),
            };

            return Column(
              children: [
                Expanded(flex: 2, child: _buildArView(state)),
                Expanded(
                  flex: 3,
                  child: Stack(
                    children: [
                      GoogleMap(
                        onMapCreated: (controller) {
                          _mapController = controller;
                        },
                        initialCameraPosition: CameraPosition(
                          target: state.fusedPosition != null
                              ? LatLng(
                                  state.fusedPosition!.latitude,
                                  state.fusedPosition!.longitude,
                                )
                              : const LatLng(0, 0),
                          zoom: 18.0,
                        ),
                        polylines: polylines,
                        markers: markers,
                        zoomControlsEnabled: false,
                        myLocationButtonEnabled: false,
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
    if (Platform.isAndroid) {
      return PlatformViewLink(
        viewType: 'arcore_view',
        surfaceFactory: (context, controller) {
          return AndroidViewSurface(
            controller: controller as AndroidViewController,
            gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
          );
        },
        onCreatePlatformView: (params) {
          return PlatformViewsService.initExpensiveAndroidView(
              id: params.id,
              viewType: 'arcore_view',
              layoutDirection: TextDirection.ltr,
              creationParamsCodec: const StandardMessageCodec(),
              onFocus: () {
                params.onFocusChanged(true);
              },
            )
            ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
            ..create();
        },
      );
    }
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
