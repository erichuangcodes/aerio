import 'package:flutter/material.dart';
import 'dart:math';
import 'dart:ui';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

// ============================================================
// CONFIGURATION — Update these for your environment
// ============================================================
const String kServerIP = 'YOUR_SERVER_IP'; // e.g. '192.168.1.100'
const int kServerPort = 8080;
const String kServerUrl = 'http://$kServerIP:$kServerPort';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aerio Mask',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color.fromARGB(255, 50, 167, 194)),
        useMaterial3: true,
      ),
      home: const MyHomePage(title: 'Aerio Dashboard'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  double _volume = 0.5;
  int _selectedIndex = 0;
  int _hoveredIndex = -1;

  void _onItemTapped(int index) => setState(() => _selectedIndex = index);

  Widget buildAQIDisplay({required double value, required String location}) {
    return CleanAQIGauge(
      location: location,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Container(color: const Color.fromARGB(255, 194, 247, 255)),
          Positioned(
              top: -100,
              left: -100,
              child:
                  _buildBlob(const Color.fromARGB(255, 32, 224, 254), 250)),
          Positioned(
              top: 100,
              right: -150,
              child:
                  _buildBlob(const Color.fromARGB(255, 72, 230, 254), 300)),
          Positioned(
              bottom: -120,
              left: 60,
              child:
                  _buildBlob(const Color.fromARGB(255, 113, 235, 254), 500)),
          Container(
              color: const Color.fromARGB(255, 235, 252, 255)
                  .withOpacity(0.8)),
          Column(
            children: [
              const SizedBox(height: 30),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 30),
                child: HeaderSection(),
              ),
              const SizedBox(height: 10),
              Flexible(
                  child: buildAQIDisplay(
                      value: 45,
                      location: "New York\nUnited States")),
              VolumeControl(
                onVolumeChanged: (value) {
                  setState(() => _volume = value);
                  saveVolumeToJson(value);
                },
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const FilterStatusBlock(),
                  const SizedBox(width: 20),
                  Expanded(
                    child: PollutantSliders(
                      values: const {
                        'CO': 30.0,
                        'NO2': 45.0,
                        'VOCs': 60.0,
                        'CO2': 75.0,
                      },
                    ),
                  ),
                ],
              ),
              const HourlyBreathRateGraph(),
              SizedBox(
                  height: MediaQuery.of(context).padding.bottom + 10),
            ],
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: buildBottomNavBar(
              selectedIndex: _selectedIndex,
              hoveredIndex: _hoveredIndex,
              onItemTapped: _onItemTapped,
              onHoverChanged: (i) => setState(() => _hoveredIndex = i),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> saveVolumeToJson(double volume) async {
    final data = {
      'volume': volume,
      'timestamp': DateTime.now().toIso8601String(),
    };

    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/volume_data.json');
    await file.writeAsString(jsonEncode(data));
  }

  Widget _buildBlob(Color c, double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [c.withOpacity(0.6), c.withOpacity(0.2)],
          ),
        ),
      );
}

// ============================================================
// Header
// ============================================================
class HeaderSection extends StatelessWidget {
  const HeaderSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Row(children: [
          Text('Hello, ',
              style: TextStyle(fontSize: 24, color: Color(0xFF004E66))),
          Text('Lewis',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF004E66))),
        ]),
        Text('Welcome to Aerio.',
            style: TextStyle(
                fontSize: 10, height: 2.5, color: Color(0xFF001F29))),
      ],
    );
  }
}

// ============================================================
// AQI Gauge
// ============================================================
class CleanAQIGauge extends StatefulWidget {
  final String location;

  const CleanAQIGauge({
    super.key,
    required this.location,
  });

  @override
  State<CleanAQIGauge> createState() => _CleanAQIGaugeState();
}

class _CleanAQIGaugeState extends State<CleanAQIGauge> {
  late String _timeString;
  late final Timer _timer;
  double _aqiValue = 0;
  String _qualityText = "Loading...";
  bool _isLoading = true;
  String? _errorMessage;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _timeString = '';
    _updateTime();
    _timer = Timer.periodic(
        const Duration(seconds: 1), (Timer t) => _updateTime());
    _initPolling();
  }

  void _initPolling() async {
    // Poll the server directly for AQI data
    _pollingTimer =
        Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        final response =
            await http.get(Uri.parse('$kServerUrl/sensor_data'));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final vocIndex = (data['vocIndex'] ?? 0).toDouble();
          final convertedAQI = _convertVOCToAQI(vocIndex);

          if ((convertedAQI - _aqiValue).abs() > 1.0) {
            setState(() {
              _aqiValue = convertedAQI;
              _qualityText = _getAQILabel(convertedAQI);
            });
          }
        }
      } catch (e) {
        // Silently retry on next poll
      } finally {
        if (_isLoading) {
          setState(() => _isLoading = false);
        }
      }
    });
  }

  double _convertVOCToAQI(double vocIndex) {
    return (vocIndex / 500) * 500;
  }

  String _getAQILabel(double value) {
    if (value <= 50) return "Good";
    if (value <= 100) return "Moderate";
    if (value <= 150) return "Sensitive";
    if (value <= 200) return "Unhealthy";
    if (value <= 300) return "Very Unhealthy";
    return "Hazardous";
  }

  void _updateTime() {
    final now = DateTime.now();
    setState(() {
      _timeString =
          "${_formatTime(now.hour)}:${_formatTime(now.minute)}:${_formatTime(now.second)}";
    });
  }

  String _formatTime(int value) => value.toString().padLeft(2, '0');

  @override
  void dispose() {
    _timer.cancel();
    _pollingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.19,
      width: MediaQuery.of(context).size.width * 0.85,
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
      margin: const EdgeInsets.only(top: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _timeString,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF004E66),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.location,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF006F8F),
                  ),
                ),
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                          fontSize: 12, color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20.0),
            child: SizedBox(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    painter: _GaugeTrackPainter(),
                    size: const Size(120, 120),
                  ),
                  if (!_isLoading)
                    CustomPaint(
                      painter: _GaugeIndicatorPainter(_aqiValue),
                      size: const Size(120, 120),
                    ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isLoading)
                        const CircularProgressIndicator(
                          color: Color(0xFF004E66),
                          strokeWidth: 2,
                        )
                      else
                        Text(
                          _aqiValue.toInt().toString(),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF004E66),
                          ),
                        ),
                      Text(
                        _qualityText,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF006F8F),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Pollutant Sliders
// ============================================================
class PollutantSliders extends StatefulWidget {
  final Map<String, double> values;

  const PollutantSliders({super.key, required this.values});

  @override
  State<PollutantSliders> createState() => _PollutantSlidersState();
}

class _PollutantSlidersState extends State<PollutantSliders> {
  late Map<String, double> _currentValues;
  int _hoveredIndex = -1;

  @override
  void initState() {
    super.initState();
    _currentValues = Map<String, double>.from(widget.values);
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int i = 0; i < _currentValues.entries.length; i++)
              PollutantSliderRow(
                pollutant: _currentValues.entries.elementAt(i).key,
                value: _currentValues.entries.elementAt(i).value,
                isHovered: _hoveredIndex == i,
                onHover: (isHovering) {
                  setState(() {
                    _hoveredIndex = isHovering ? i : -1;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }
}

class PollutantSliderRow extends StatefulWidget {
  final String pollutant;
  final double value;
  final bool isHovered;
  final Function(bool) onHover;

  const PollutantSliderRow({
    super.key,
    required this.pollutant,
    required this.value,
    required this.isHovered,
    required this.onHover,
  });

  @override
  State<PollutantSliderRow> createState() => _PollutantSliderRowState();
}

class _PollutantSliderRowState extends State<PollutantSliderRow> {
  final Map<String, String> _pollutantImpacts = {
    'CO': 'Reduces oxygen \ndelivery in blood',
    'CO2': 'Needs ventilation \nif the levels elevated.',
    'VOCs': 'Causes headaches possibly even \nlead to organ damage.',
    'NO2': 'Triggers asthma \npotentially lead to \nlung inflammation.',
  };
  final Map<String, String> _pollutantImpacts2 = {
    'CO': 'Carbon Monoxide',
    'CO2': 'Carbon Dioxide',
    'VOCs': 'Volatile Organic Compounds',
    'NO2': 'Nitrogen Dioxide',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 37.5,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: MouseRegion(
        onEnter: (_) => widget.onHover(true),
        onExit: (_) => widget.onHover(false),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 40,
              child: Center(
                child: Text(
                  widget.pollutant,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF006F8F),
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SliderTheme(
                        data: SliderThemeData(
                          activeTrackColor: const Color(0xFF004E66),
                          inactiveTrackColor:
                              const Color(0xFFD0F4F8).withOpacity(0.5),
                          disabledActiveTrackColor:
                              const Color(0xFF004E66),
                          disabledInactiveTrackColor:
                              const Color(0xFFD0F4F8).withOpacity(0.5),
                          trackHeight: 4.0,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 0.0,
                            disabledThumbRadius: 0.0,
                          ),
                        ),
                        child: Slider(
                          value: widget.value,
                          onChanged: null,
                          min: 0.0,
                          max: 100.0,
                        ),
                      ),
                      if (widget.isHovered)
                        Positioned(
                          left: -10,
                          bottom: 40,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF004E66),
                              borderRadius: BorderRadius.circular(4),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _pollutantImpacts2[
                                          widget.pollutant] ??
                                      '',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  _pollutantImpacts[
                                          widget.pollutant] ??
                                      '',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFFA0E6FF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// Filter Status
// ============================================================
class FilterStatusBlock extends StatelessWidget {
  const FilterStatusBlock({super.key});

  @override
  Widget build(BuildContext context) {
    const filterHealth = 75;
    const daysLeft = 150;

    final statusColor = filterHealth > 70
        ? const Color(0xFF00C853)
        : filterHealth > 40
            ? const Color(0xFFFFD600)
            : const Color(0xFFFF5252);

    return Padding(
      padding: const EdgeInsets.only(top: 1.0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: EdgeInsets.only(
            left: MediaQuery.of(context).size.width * 0.075,
          ),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 6.0),
                child: Text(
                  'Filter Status',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF004E66),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 80,
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(80, 40),
                      painter: _FilterArcPainter(
                        percent: 1.0,
                        color:
                            const Color(0xFFD0F4F8).withOpacity(0.5),
                      ),
                    ),
                    CustomPaint(
                      size: const Size(80, 40),
                      painter: _FilterArcPainter(
                        percent: filterHealth / 100,
                        color: statusColor,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 20.0),
                      child: Text(
                        '$filterHealth%',
                        style: TextStyle(
                          fontSize: 16,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(top: 10.0),
                child: Text(
                  daysLeft > 0 ? '$daysLeft days left' : 'Replace now',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterArcPainter extends CustomPainter {
  final double percent;
  final Color color;

  _FilterArcPainter({required this.percent, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height);
    final radius = size.width / 2;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      pi,
      pi * percent,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _FilterArcPainter oldDelegate) {
    return oldDelegate.percent != percent || oldDelegate.color != color;
  }
}

// ============================================================
// Breath Rate Graph
// ============================================================
class HourlyBreathRateGraph extends StatelessWidget {
  const HourlyBreathRateGraph({super.key});

  @override
  Widget build(BuildContext context) {
    final List<double> breathRates = List.generate(24, (index) {
      double base = 12 + (8 * sin(index / 24 * 2 * pi));
      final random = Random(index);
      return (base + random.nextDouble() * 4).clamp(10.0, 30.0);
    });

    return Container(
      height: 175,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: const EdgeInsets.fromLTRB(30, 10, 30, 0),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Breath Rate',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF004E66),
                ),
              ),
              Text(
                '${breathRates[DateTime.now().hour].toStringAsFixed(1)} BPM',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF004E66),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Hourly average',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFF006F8F),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxHeight = constraints.maxHeight;
                final maxBPM =
                    breathRates.reduce(max).ceilToDouble();

                return Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: maxHeight - 20,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: List.generate(24, (index) {
                          if (index % 3 != 0)
                            return const SizedBox.shrink();

                          final rate = breathRates[index];
                          final barHeight =
                              (rate / maxBPM) * (maxHeight - 20);
                          final isCurrentHour =
                              index == DateTime.now().hour;

                          return Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 1.0),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.end,
                                children: [
                                  Container(
                                    height: barHeight,
                                    width: 6,
                                    decoration: BoxDecoration(
                                      color: isCurrentHour
                                          ? const Color(0xFF004E66)
                                          : const Color(0xFF008DB8)
                                              .withOpacity(0.7),
                                      borderRadius:
                                          const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    SizedBox(
                      height: 20,
                      child: Row(
                        children: List.generate(24, (index) {
                          if (index % 3 != 0)
                            return const SizedBox.shrink();

                          final isCurrentHour =
                              index == DateTime.now().hour;

                          return Expanded(
                            child: Center(
                              child: Text(
                                index == 0
                                    ? '12a'
                                    : index == 12
                                        ? '12p'
                                        : index < 12
                                            ? '$index'
                                            : '${index - 12}',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isCurrentHour
                                      ? const Color(0xFF004E66)
                                      : const Color(0xFF006F8F),
                                  fontWeight: isCurrentHour
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Gauge Painters
// ============================================================
class _GaugeTrackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    final paint = Paint()
      ..color = const Color(0xFFd0f4f8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        pi,
        pi,
        false,
        paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GaugeIndicatorPainter extends CustomPainter {
  final double value;
  _GaugeIndicatorPainter(this.value);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    final angle = pi * (value / 500);
    final paint = Paint()
      ..shader = const LinearGradient(colors: [Colors.green, Colors.red])
          .createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), pi,
        angle, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ============================================================
// Volume / Fan Control
// ============================================================
class VolumeControl extends StatefulWidget {
  final ValueChanged<double> onVolumeChanged;

  const VolumeControl({super.key, required this.onVolumeChanged});

  @override
  State<VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<VolumeControl> {
  double _volume = 0.5;

  void sendFanSpeed(double volume) async {
    final int speed = (volume * 255).round();
    final url = Uri.parse('$kServerUrl/fan_speed');

    try {
      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"speed": speed}),
      );

      if (response.statusCode == 200) {
        print("Fan speed sent: $speed");
      } else {
        print("Error from server: ${response.body}");
      }
    } catch (e) {
      print("Failed to send fan speed: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 50),
      child: Row(
        children: [
          const Icon(Icons.volume_up,
              color: Color(0xFF004E66), size: 20),
          const SizedBox(width: 8.0),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                activeTrackColor: const Color(0xFF004E66),
                inactiveTrackColor: const Color(0xFFD0F4F8),
                thumbColor: const Color(0xFF004E66),
                overlayColor: Colors.transparent,
                trackHeight: 2.0,
                thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6.0),
              ),
              child: Slider(
                value: _volume,
                onChanged: (value) {
                  setState(() => _volume = value);
                  widget.onVolumeChanged(value);
                  sendFanSpeed(value);
                },
                min: 0.0,
                max: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Bottom Navigation Bar
// ============================================================
PreferredSizeWidget buildBottomNavBar({
  required int selectedIndex,
  required int hoveredIndex,
  required void Function(int) onItemTapped,
  required void Function(int) onHoverChanged,
}) {
  final icons = [Icons.home, Icons.search, Icons.settings];
  final labels = ['Home', 'Search', 'Settings'];

  return PreferredSize(
    preferredSize: const Size.fromHeight(60),
    child: ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: const Color(0xFFE9FCFF).withOpacity(0.3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(3, (i) {
              final isHovered = hoveredIndex == i;
              final isSelected = selectedIndex == i;
              final col = isSelected
                  ? const Color(0xFF004E66)
                  : isHovered
                      ? const Color(0xFF006F8F)
                      : const Color(0xFF008DB8);

              return MouseRegion(
                onEnter: (_) => onHoverChanged(i),
                onExit: (_) => onHoverChanged(-1),
                child: GestureDetector(
                  onTap: () => onItemTapped(i),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icons[i], color: col, size: 24),
                      const SizedBox(height: 4),
                      Text(labels[i],
                          style:
                              TextStyle(color: col, fontSize: 12)),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    ),
  );
}
