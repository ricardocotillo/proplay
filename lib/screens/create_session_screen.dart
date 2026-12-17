import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:proplay/bloc/create_session/create_session_bloc.dart';
import 'package:proplay/models/group_model.dart';
import 'package:proplay/models/session_template_model.dart';
import 'package:proplay/services/group_service.dart';
import 'package:proplay/services/session_service.dart';
import 'package:proplay/services/storage_service.dart';
import 'package:proplay/services/user_service.dart';
import 'package:proplay/utils/app_paths.dart';
import 'package:proplay/utils/min_players.dart';
import 'package:proplay/utils/recurrence.dart';
import 'package:proplay/utils/sports.dart';
import 'package:proplay/utils/manage_event.dart';
import 'package:proplay/utils/auth_helper.dart';
import 'package:proplay/widgets/location_picker.dart';
import 'package:proplay/widgets/step_indicator.dart';

class CreateSessionScreen extends StatelessWidget {
  final String groupId;
  const CreateSessionScreen({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CreateSessionBloc(
        sessionService: SessionService(),
        storageService: StorageService(),
      ),
      child: _CreateSessionContent(groupId: groupId),
    );
  }
}

class _CreateSessionContent extends StatefulWidget {
  final String groupId;
  const _CreateSessionContent({required this.groupId});

  @override
  State<_CreateSessionContent> createState() => _CreateSessionContentState();
}

class _CreateSessionContentState extends State<_CreateSessionContent> {
  // Step management
  final PageController _pageController = PageController();
  int _currentStep = 0;

  // Step 1: Location data
  double? _locationLat;
  double? _locationLng;
  String? _locationAddress;
  String? _locationDistrict;

  // Step 2: Date/time data
  DateTime? _eventDate;
  TimeOfDay? _eventTime;
  TimeOfDay? _eventEndTime;

  // Step 3: Form data
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _maxPlayersController = TextEditingController();
  final _minPlayersController = TextEditingController();
  int _occurrences = 1;
  final _costPerPlayerController = TextEditingController();
  final _formatController = TextEditingController();
  String? _desiredGender;
  RangeValues _ageRange = const RangeValues(18, 80);
  bool _isPrivate = false;
  String? _sport; // open events only: there is no group to take it from
  XFile? _banner;
  Uint8List? _bannerBytes;

  // Group data
  GroupModel? _group;
  bool _isLoadingGroup = true;
  bool _allowed = true;

  static const List<String> _stepLabels = ['Ubicación', 'Fecha', 'Detalles'];

  @override
  void initState() {
    super.initState();
    if (_isOpen) {
      _allowed = canCreateOpenEvent(
        superUser: context.currentUser?.superUser == true,
      );
      _isLoadingGroup = false;
    } else {
      _loadGroup();
    }
  }

  /// No group: an open event (always public).
  bool get _isOpen => widget.groupId.isEmpty;

  /// Where to land when there is nothing to pop.
  String get _fallbackPath => _isOpen ? '/' : groupPath(widget.groupId);

  Future<void> _pickBanner() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _banner = picked;
        _bannerBytes = bytes;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cargar la imagen')),
      );
    }
  }

  Future<void> _loadGroup() async {
    try {
      final uid = context.currentUser?.uid ?? '';
      final groupService = GroupService(userService: UserService());
      final group = await groupService.getGroup(widget.groupId);
      final role = await groupService.getMemberRole(widget.groupId, uid);
      if (mounted) {
        setState(() {
          _group = group;
          _allowed = canCreateEvent(
            superUser: context.currentUser?.superUser == true,
            groupRole: role,
          );
          _isLoadingGroup = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingGroup = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al cargar el grupo: $e')));
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _titleController.dispose();
    _maxPlayersController.dispose();
    _minPlayersController.dispose();
    _costPerPlayerController.dispose();
    _formatController.dispose();
    super.dispose();
  }

  void _goToNextStep() {
    if (_currentStep < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep++);
    }
  }

  void _goToPreviousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep--);
    }
  }

  void _goToStep(int step) {
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
    setState(() => _currentStep = step);
  }

  bool get _isStep2Valid {
    if (_eventDate == null || _eventTime == null || _eventEndTime == null) {
      return false;
    }
    final start = DateTime(
      _eventDate!.year,
      _eventDate!.month,
      _eventDate!.day,
      _eventTime!.hour,
      _eventTime!.minute,
    );
    final end = DateTime(
      _eventDate!.year,
      _eventDate!.month,
      _eventDate!.day,
      _eventEndTime!.hour,
      _eventEndTime!.minute,
    );
    return end.isAfter(start);
  }

  void _validateAndGoToStep3() {
    if (!_isStep2Valid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Por favor, completa las fechas y horas correctamente.',
          ),
        ),
      );
      return;
    }
    _goToNextStep();
  }

  void _submitForm() {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = context.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Debes iniciar sesión para crear una sesión.'),
        ),
      );
      return;
    }

    final sport = _isOpen ? _sport : _group?.sport;
    if (sport == null || sport.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isOpen
                ? 'Selecciona un deporte.'
                : 'Error: El grupo no tiene deporte asignado.',
          ),
        ),
      );
      return;
    }

    if (_desiredGender == null || _desiredGender!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor, selecciona el género deseado.'),
        ),
      );
      return;
    }

    final eventDateTime = DateTime(
      _eventDate!.year,
      _eventDate!.month,
      _eventDate!.day,
      _eventTime!.hour,
      _eventTime!.minute,
    );
    final eventEndDateTime = DateTime(
      _eventDate!.year,
      _eventDate!.month,
      _eventDate!.day,
      _eventEndTime!.hour,
      _eventEndTime!.minute,
    );

    final maxPlayers = int.parse(_maxPlayersController.text);
    final costPerPlayer = double.parse(_costPerPlayerController.text);
    final totalCost = costPerPlayer * maxPlayers;

    final template = SessionTemplateModel(
      groupId: widget.groupId,
      creatorId: currentUser.uid,
      title: _titleController.text,
      eventDate: Timestamp.fromDate(eventDateTime),
      eventEndDate: Timestamp.fromDate(eventEndDateTime),
      maxPlayers: maxPlayers,
      minPlayers: int.tryParse(_minPlayersController.text.trim()),
      totalCost: totalCost,
      costPerPlayer: costPerPlayer,
      isPrivate: _isOpen ? false : _isPrivate,
      sport: sport,
      minAge: _ageRange.start.round(),
      maxAge: _ageRange.end.round(),
      desiredGender: _desiredGender!,
      locationLat: _locationLat,
      locationLng: _locationLng,
      locationAddress: _locationAddress,
      district: _locationDistrict,
      format: _formatController.text.trim().isEmpty
          ? null
          : _formatController.text.trim(),
    );

    context.read<CreateSessionBloc>().add(
      CreateSessionTemplate(
        template,
        banner: _banner,
        occurrences: _occurrences,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crear evento'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(_fallbackPath),
        ),
      ),
      body: _isLoadingGroup
          ? const Center(child: CircularProgressIndicator())
          : !_allowed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      _isOpen
                          ? 'Publicar eventos está disponible para '
                                'organizadores verificados.'
                          : 'Publicar eventos está disponible para '
                                'organizadores verificados de este grupo.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => context.go(_fallbackPath),
                      child: Text(
                        _isOpen ? 'Volver al inicio' : 'Volver al grupo',
                      ),
                    ),
                  ],
                ),
              ),
            )
          : BlocListener<CreateSessionBloc, CreateSessionState>(
              listener: (context, state) {
                if (state is SessionCreationSuccess) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _occurrences > 1
                            ? '$_occurrences eventos creados exitosamente'
                            : 'Evento creado exitosamente',
                      ),
                    ),
                  );
                  context.canPop()
                      ? context.pop(true)
                      : context.go(_fallbackPath);
                }
                if (state is SessionCreationFailure) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: ${state.message}')),
                  );
                }
              },
              child: Column(
                children: [
                  StepIndicator(
                    currentStep: _currentStep,
                    totalSteps: 3,
                    stepLabels: _stepLabels,
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildLocationStep(),
                        _buildDateTimeStep(),
                        _buildDetailsStep(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildLocationStep() {
    return LocationPicker(
      initialLat: _locationLat,
      initialLng: _locationLng,
      onLocationSelected: (result) {
        setState(() {
          _locationLat = result.lat;
          _locationLng = result.lng;
          _locationAddress = result.address;
          _locationDistrict = result.district;
        });
        _goToNextStep();
      },
    );
  }

  Widget _buildDateTimeStep() {
    final dateFormat = DateFormat.yMMMd('es');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Location summary
          _buildSummaryCard(
            icon: Icons.location_on,
            title: 'Ubicación',
            subtitle: _locationAddress ?? 'No seleccionada',
            onTap: () => _goToStep(0),
          ),
          const SizedBox(height: 24),

          // Start date/time
          Text(
            'Fecha y hora de inicio',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildDatePickerField(
                  date: _eventDate,
                  dateFormat: dateFormat,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _eventDate ?? DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2101),
                    );
                    if (picked != null) {
                      setState(() => _eventDate = picked);
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildTimePickerField(
                  time: _eventTime,
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _eventTime ?? TimeOfDay.now(),
                    );
                    if (picked != null) {
                      setState(() => _eventTime = picked);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // End time
          Text(
            'Hora de finalización',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _buildTimePickerField(
            time: _eventEndTime,
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: _eventEndTime ?? _eventTime ?? TimeOfDay.now(),
              );
              if (picked != null) {
                setState(() => _eventEndTime = picked);
              }
            },
          ),
          const SizedBox(height: 32),

          // Navigation buttons
          Row(
            children: [
              TextButton.icon(
                onPressed: _goToPreviousStep,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Atrás'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _validateAndGoToStep3,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Siguiente'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsStep() {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm', 'es');

    String formatDateTime(DateTime? date, TimeOfDay? time) {
      if (date == null || time == null) return 'No seleccionado';
      final dt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      return dateFormat.format(dt);
    }

    String formatTime(DateTime? date, TimeOfDay? time) {
      if (date == null || time == null) return 'No seleccionado';
      final dt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      return DateFormat.jm('es').format(dt);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Summaries
            _buildSummaryCard(
              icon: Icons.location_on,
              title: 'Ubicación',
              subtitle: _locationAddress ?? 'No seleccionada',
              onTap: () => _goToStep(0),
            ),
            const SizedBox(height: 8),
            _buildSummaryCard(
              icon: Icons.calendar_today,
              title: 'Fecha y hora',
              subtitle:
                  '${formatDateTime(_eventDate, _eventTime)} - ${formatTime(_eventDate, _eventEndTime)}',
              onTap: () => _goToStep(1),
            ),
            const SizedBox(height: 24),

            // Title
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Título',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  value!.isEmpty ? 'Por favor, ingresa un título' : null,
            ),
            const SizedBox(height: 16),

            // Sport: an open event has no group to take it from
            if (_isOpen) ...[
              DropdownButtonFormField<String>(
                initialValue: _sport,
                decoration: const InputDecoration(
                  labelText: 'Deporte',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final s in kSports)
                    DropdownMenuItem(value: s.value, child: Text(s.display)),
                ],
                onChanged: (value) => setState(() => _sport = value),
                validator: (value) => (value == null || value.isEmpty)
                    ? 'Selecciona un deporte'
                    : null,
              ),
              const SizedBox(height: 16),
            ],

            // Max players
            TextFormField(
              controller: _maxPlayersController,
              decoration: const InputDecoration(
                labelText: 'Máximo de jugadores',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              validator: maxPlayersError,
            ),
            const SizedBox(height: 16),

            // Optional minimum: the server cancels and refunds if it is not
            // reached 24 h before the start.
            TextFormField(
              controller: _minPlayersController,
              decoration: const InputDecoration(
                labelText: 'Mínimo de jugadores (opcional)',
                helperText:
                    'Si 24 h antes no llegan, el evento se cancela y se '
                    'devuelve el saldo a todos.',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              validator: (value) => minPlayersError(
                value,
                maxPlayers: int.tryParse(_maxPlayersController.text),
                start: _eventDate == null || _eventTime == null
                    ? null
                    : DateTime(
                        _eventDate!.year,
                        _eventDate!.month,
                        _eventDate!.day,
                        _eventTime!.hour,
                        _eventTime!.minute,
                      ),
                now: DateTime.now(),
              ),
            ),
            const SizedBox(height: 16),

            // Weekly repeat: the copies are created now, one batch.
            DropdownButtonFormField<int>(
              initialValue: _occurrences,
              decoration: const InputDecoration(
                labelText: 'Repetir',
                helperText:
                    'Se crean todos ahora, con el mismo precio y cupos. Cada '
                    'evento se puede cancelar por separado.',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
              ),
              items: [
                for (var n = 1; n <= kMaxOccurrences; n++)
                  DropdownMenuItem(value: n, child: Text(occurrencesLabel(n))),
              ],
              onChanged: (v) => setState(() => _occurrences = v ?? 1),
            ),
            const SizedBox(height: 16),

            // Cost per player
            TextFormField(
              controller: _costPerPlayerController,
              decoration: const InputDecoration(
                labelText: 'Precio por jugador',
                border: OutlineInputBorder(),
                prefixText: 'PEN ',
              ),
              keyboardType: TextInputType.number,
              validator: (value) => value!.isEmpty
                  ? 'Por favor, ingresa el costo por jugador'
                  : null,
            ),
            const SizedBox(height: 16),

            // Age range
            _buildAgeRangeField(),
            const SizedBox(height: 16),

            // Gender dropdown
            DropdownButtonFormField<String>(
              initialValue: _desiredGender,
              decoration: const InputDecoration(
                labelText: 'Género deseado',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'any', child: Text('Cualquiera')),
                DropdownMenuItem(value: 'male', child: Text('Masculino')),
                DropdownMenuItem(value: 'female', child: Text('Femenino')),
              ],
              onChanged: (value) => setState(() => _desiredGender = value),
              validator: (value) => (value == null || value.isEmpty)
                  ? 'Por favor, selecciona una opción'
                  : null,
            ),
            const SizedBox(height: 16),

            // Banner (optional)
            if (_bannerBytes != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.memory(_bannerBytes!, fit: BoxFit.cover),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() {
                    _banner = null;
                    _bannerBytes = null;
                  }),
                  child: const Text('Quitar'),
                ),
              ),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _pickBanner,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Banner (opcional): elegir imagen'),
                ),
              ),
            const SizedBox(height: 16),

            // Format (optional), e.g. "7 vs 7"
            TextFormField(
              controller: _formatController,
              decoration: const InputDecoration(
                labelText: 'Formato (opcional)',
                hintText: 'Ej. 7 vs 7',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // Private checkbox (an open event is always public)
            if (!_isOpen)
              CheckboxListTile(
                title: const Text('Evento privado'),
                subtitle: const Text(
                  'Solo los miembros del grupo podrán ver este evento',
                ),
                value: _isPrivate,
                onChanged: (value) =>
                    setState(() => _isPrivate = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            const SizedBox(height: 24),

            // Navigation buttons
            Row(
              children: [
                TextButton.icon(
                  onPressed: _goToPreviousStep,
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Atrás'),
                ),
                const Spacer(),
                BlocBuilder<CreateSessionBloc, CreateSessionState>(
                  builder: (context, state) {
                    if (state is CreateSessionLoading) {
                      return const CircularProgressIndicator();
                    }
                    return FilledButton.icon(
                      onPressed: _submitForm,
                      icon: const Icon(Icons.check),
                      label: const Text('Crear evento'),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.edit, size: 20),
        onTap: onTap,
      ),
    );
  }

  Widget _buildDatePickerField({
    required DateTime? date,
    required DateFormat dateFormat,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                date != null ? dateFormat.format(date) : 'Seleccionar fecha',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimePickerField({
    required TimeOfDay? time,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        ),
        child: Row(
          children: [
            const Icon(Icons.access_time, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                time != null ? time.format(context) : 'Seleccionar hora',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgeRangeField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Rango de edad: ${_ageRange.start.round()} - ${_ageRange.end.round()}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        RangeSlider(
          values: _ageRange,
          min: 18,
          max: 80,
          divisions: 62,
          labels: RangeLabels(
            '${_ageRange.start.round()}',
            '${_ageRange.end.round()}',
          ),
          onChanged: (newRange) => setState(() => _ageRange = newRange),
        ),
      ],
    );
  }
}
