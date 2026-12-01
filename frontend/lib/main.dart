import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';
import 'models.dart';

const _ink = Color(0xFF20231D);
const _muted = Color(0xFF777B70);
const _paper = Color(0xFFF6F7F2);
const _line = Color(0xFFE4E6DE);
const _lime = Color(0xFFC9EF5C);

void main() => runApp(const InventariarApp());

class InventariarApp extends StatelessWidget {
  const InventariarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InventariAR',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _paper,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF62772C),
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _paper,
          foregroundColor: _ink,
          centerTitle: false,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: _line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: _line),
          ),
        ),
      ),
      home: const AppRoot(),
    );
  }
}

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  static const _tokenKey = 'inventariar_token';
  static const _userKey = 'inventariar_user';
  final _api = ApiService();
  String? _token;
  InventariarUser? _user;
  List<Equipment> _items = [];
  int _tab = 0;
  bool _ready = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
      final rawUser = prefs.getString(_userKey);
      if (token != null && rawUser != null) {
        final user = InventariarUser.fromJson(
          jsonDecode(rawUser) as Map<String, dynamic>,
        );
        _token = token;
        _user = user;
        _api.token = token;
      }
      if (mounted) setState(() => _ready = true);
      if (_token != null) await _loadEquipment();
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _ready = true;
          _error = 'Não foi possível restaurar a sessão salva: $error';
        });
      }
    } on TypeError catch (error) {
      if (mounted) {
        setState(() {
          _ready = true;
          _error = 'Os dados da sessão salva estão inválidos: $error';
        });
      }
    }
  }

  Future<void> _authenticate(
    String email,
    String password, [
    String? nome,
  ]) async {
    final (token, user) = await _api.authenticate(
      email: email,
      password: password,
      nome: nome,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
    _api.token = token;
    if (!mounted) return;
    setState(() {
      _token = token;
      _user = user;
      _tab = 0;
      _error = null;
    });
    await _loadEquipment();
  }

  Future<void> _signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    _api.token = null;
    if (!mounted) return;
    setState(() {
      _token = null;
      _user = null;
      _items = [];
      _error = null;
    });
  }

  Future<void> _loadEquipment({String query = ''}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _api.listEquipment(query: query);
      if (mounted) setState(() => _items = items);
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await _signOut();
      } else if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveEquipment(
    Equipment? item,
    Map<String, dynamic> fields,
  ) async {
    if (item == null) {
      await _api.createEquipment(fields);
    } else {
      await _api.updateEquipment(item.id, fields);
    }
    await _loadEquipment();
  }

  Future<void> _deleteEquipment(Equipment item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir equipamento?'),
        content: Text(
          'Excluir ${item.nome} (${item.tombamento}) e seu histórico?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _api.deleteEquipment(item.id);
      await _loadEquipment();
    } on ApiException catch (error) {
      await _reportApiError(error);
    }
  }

  Future<void> _moveEquipment(Equipment item) async {
    final fields = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => MovementDialog(item: item),
    );
    if (fields == null) return;
    try {
      await _api.moveEquipment(item.id, fields);
      await _loadEquipment();
      _showMessage('Movimentação registrada.');
    } on ApiException catch (error) {
      await _reportApiError(error);
    }
  }

  Future<void> _createOrEdit([Equipment? item]) async {
    final fields = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => EquipmentDialog(item: item),
    );
    if (fields == null) return;
    try {
      await _saveEquipment(item, fields);
      _showMessage(item == null
          ? 'Equipamento cadastrado.'
          : 'Equipamento atualizado.');
    } on ApiException catch (error) {
      await _reportApiError(error);
    }
  }

  Future<void> _reportApiError(ApiException error) async {
    if (error.statusCode == 401) {
      await _signOut();
    } else {
      _showMessage(error.message);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_token == null) {
      return AuthScreen(
        initialError: _error,
        onAuthenticate: _authenticate,
      );
    }

    final pages = [
      DashboardPage(
        items: _items,
        loading: _loading,
        error: _error,
        onRefresh: _loadEquipment,
        onShowEquipment: () => setState(() => _tab = 1),
      ),
      EquipmentPage(
        items: _items,
        loading: _loading,
        error: _error,
        onSearch: (query) => _loadEquipment(query: query),
        onRefresh: _loadEquipment,
        onEdit: _createOrEdit,
        onMove: _moveEquipment,
        onDelete: _deleteEquipment,
      ),
      CreatePage(onCreate: () => _createOrEdit()),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _lime,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Text(
                'I',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'InventariAR',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          if (_user != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(
                child: Text(
                  _user!.nome,
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Sair',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) {
          setState(() => _tab = index);
          if (index != 2) _loadEquipment();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Visão geral',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Equipamentos',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            selectedIcon: Icon(Icons.add_box),
            label: 'Cadastrar',
          ),
        ],
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    required this.onAuthenticate,
    this.initialError,
    super.key,
  });

  final Future<void> Function(String, String, [String?]) onAuthenticate;
  final String? initialError;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onAuthenticate(
        _email.text.trim(),
        _password.text,
        _register ? _name.text.trim() : null,
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Falha ao autenticar: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Card(
              color: Colors.white,
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Eyebrow('INVENTARIAR · PATRIMÔNIO'),
                      const SizedBox(height: 12),
                      Text(
                        _register ? 'Crie seu acesso.' : 'Bem-vindo de volta.',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Entre para acessar o painel de inventário.',
                        style: TextStyle(color: _muted),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        _ErrorBox(_error!),
                      ],
                      const SizedBox(height: 22),
                      if (_register) ...[
                        TextFormField(
                          controller: _name,
                          maxLength: 120,
                          decoration: const InputDecoration(labelText: 'Nome'),
                          validator: (value) => value == null ||
                                  value.trim().isEmpty ||
                                  value.trim().length > 120
                              ? 'Informe seu nome (até 120 caracteres).'
                              : null,
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'E-mail'),
                        validator: (value) => value == null ||
                                !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                    .hasMatch(value.trim())
                            ? 'Informe um e-mail válido.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Senha'),
                        validator: (value) => value == null ||
                                value.length < 8 ||
                                value.length > 128
                            ? 'A senha deve ter de 8 a 128 caracteres.'
                            : null,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(_register ? 'Criar conta' : 'Entrar'),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _register = !_register;
                                  _error = null;
                                }),
                        child: Text(
                          _register
                              ? 'Já tem acesso? Entrar'
                              : 'Ainda não tem conta? Criar conta',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    required this.items,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onShowEquipment,
    super.key,
  });

  final List<Equipment> items;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final VoidCallback onShowEquipment;

  @override
  Widget build(BuildContext context) {
    final active = items.where((item) => item.status == 'ativo').length;
    final attention = items
        .where((item) => item.condicao == 'ruim' || item.condicao == 'regular')
        .length;
    final categories = items.map((item) => item.categoria).toSet().length;
    final recent = [...items]
      ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const _Eyebrow('PAINEL DE CONTROLE'),
          Text(
            'Visão geral do patrimônio.',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Acompanhe os equipamentos cadastrados e suas condições atuais.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 20),
          if (error != null) ...[
            _ErrorBox(error!),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ),
          ],
          if (loading && items.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 680 ? 4 : 2;
                return GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: columns == 4 ? 1.5 : 1.55,
                  children: [
                    _StatCard(label: 'Equipamentos', value: '${items.length}'),
                    _StatCard(
                      label: 'Ativos',
                      value: '$active',
                      caption: '${items.length - active} inativos',
                    ),
                    _StatCard(
                      label: 'Precisam de atenção',
                      value: '$attention',
                    ),
                    _StatCard(label: 'Categorias', value: '$categories'),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Últimos equipamentos',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                TextButton(
                  onPressed: onShowEquipment,
                  child: const Text('Ver todos'),
                ),
              ],
            ),
            if (recent.isEmpty)
              const _EmptyState('Cadastre o primeiro equipamento.')
            else
              ...recent.take(5).map((item) => _EquipmentTile(item: item)),
          ],
        ],
      ),
    );
  }
}

class EquipmentPage extends StatefulWidget {
  const EquipmentPage({
    required this.items,
    required this.loading,
    required this.error,
    required this.onSearch,
    required this.onRefresh,
    required this.onEdit,
    required this.onMove,
    required this.onDelete,
    super.key,
  });

  final List<Equipment> items;
  final bool loading;
  final String? error;
  final Future<void> Function(String) onSearch;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Equipment) onEdit;
  final Future<void> Function(Equipment) onMove;
  final Future<void> Function(Equipment) onDelete;

  @override
  State<EquipmentPage> createState() => _EquipmentPageState();
}

class _EquipmentPageState extends State<EquipmentPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const _Eyebrow('GESTÃO DE PATRIMÔNIO'),
          Text(
            'Equipamentos.',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pesquise por tombamento, nome, categoria ou localização.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: widget.onSearch,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar equipamento...',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Buscar',
                onPressed: () => widget.onSearch(_search.text),
                icon: const Icon(Icons.search),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.error != null) _ErrorBox(widget.error!),
          if (widget.loading && widget.items.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else if (widget.items.isEmpty)
            const _EmptyState('Nenhum equipamento encontrado.')
          else
            ...widget.items.map(
              (item) => _EquipmentTile(
                item: item,
                onEdit: () => widget.onEdit(item),
                onMove: () => widget.onMove(item),
                onDelete: () => widget.onDelete(item),
              ),
            ),
        ],
      ),
    );
  }
}

class CreatePage extends StatelessWidget {
  const CreatePage({required this.onCreate, super.key});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inventory_2_outlined, size: 54, color: _muted),
            const SizedBox(height: 12),
            Text(
              'Novo equipamento',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Preencha os dados principais do patrimônio.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('Cadastrar equipamento'),
            ),
          ],
        ),
      ),
    );
  }
}

class EquipmentDialog extends StatefulWidget {
  const EquipmentDialog({this.item, super.key});

  final Equipment? item;

  @override
  State<EquipmentDialog> createState() => _EquipmentDialogState();
}

class _EquipmentDialogState extends State<EquipmentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nome;
  late final TextEditingController _tombamento;
  late final TextEditingController _categoria;
  late final TextEditingController _local;
  late String _condicao;
  late String _status;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nome = TextEditingController(text: item?.nome ?? '');
    _tombamento = TextEditingController(text: item?.tombamento ?? '');
    _categoria = TextEditingController(text: item?.categoria ?? '');
    _local = TextEditingController(text: item?.local ?? '');
    _condicao = item?.condicao ?? 'excelente';
    _status = item?.status ?? 'ativo';
  }

  @override
  void dispose() {
    _nome.dispose();
    _tombamento.dispose();
    _categoria.dispose();
    _local.dispose();
    super.dispose();
  }

  String? _validate(String? value, int max, String field) {
    if (value == null || value.trim().isEmpty || value.trim().length > max) {
      return '$field deve ter entre 1 e $max caracteres.';
    }
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'nome': _nome.text.trim(),
      'tombamento': _tombamento.text.trim(),
      'categoria': _categoria.text.trim(),
      'local': _local.text.trim(),
      'condicao': _condicao,
      'status': _status,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.item == null
          ? 'Cadastrar equipamento'
          : 'Editar equipamento'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 440,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nome,
                  maxLength: 200,
                  decoration:
                      const InputDecoration(labelText: 'Nome do equipamento'),
                  validator: (value) => _validate(value, 200, 'Nome'),
                ),
                TextFormField(
                  controller: _tombamento,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Número de tombamento',
                  ),
                  validator: (value) => _validate(value, 80, 'Tombamento'),
                ),
                TextFormField(
                  controller: _categoria,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  validator: (value) => _validate(value, 120, 'Categoria'),
                ),
                TextFormField(
                  controller: _local,
                  maxLength: 160,
                  decoration: const InputDecoration(labelText: 'Localização'),
                  validator: (value) => _validate(value, 160, 'Localização'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _condicao,
                  decoration: const InputDecoration(labelText: 'Condição'),
                  items: _conditions
                      .map((value) => DropdownMenuItem(
                            value: value,
                            child: Text(_conditionLabel(value)),
                          ))
                      .toList(),
                  onChanged: (value) => setState(() => _condicao = value!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: _statuses
                      .map((value) => DropdownMenuItem(
                            value: value,
                            child: Text(_statusLabel(value)),
                          ))
                      .toList(),
                  onChanged: (value) => setState(() => _status = value!),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.item == null ? 'Cadastrar' : 'Salvar'),
        ),
      ],
    );
  }
}

class MovementDialog extends StatefulWidget {
  const MovementDialog({required this.item, super.key});

  final Equipment item;

  @override
  State<MovementDialog> createState() => _MovementDialogState();
}

class _MovementDialogState extends State<MovementDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _local;
  late final TextEditingController _motivo;
  late String _condicao;
  late String _status;

  @override
  void initState() {
    super.initState();
    _local = TextEditingController(text: widget.item.local);
    _motivo = TextEditingController();
    _condicao = widget.item.condicao;
    _status = widget.item.status;
  }

  @override
  void dispose() {
    _local.dispose();
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Movimentar equipamento'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 440,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${widget.item.nome} · ${widget.item.tombamento}',
                  style: const TextStyle(color: _muted),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _local,
                  maxLength: 160,
                  decoration: const InputDecoration(labelText: 'Novo local'),
                  validator: (value) => value == null ||
                          value.trim().isEmpty ||
                          value.trim().length > 160
                      ? 'Informe um local (até 160 caracteres).'
                      : null,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _condicao,
                  decoration: const InputDecoration(labelText: 'Condição'),
                  items: _conditions
                      .map((value) => DropdownMenuItem(
                            value: value,
                            child: Text(_conditionLabel(value)),
                          ))
                      .toList(),
                  onChanged: (value) => setState(() => _condicao = value!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: _statuses
                      .map((value) => DropdownMenuItem(
                            value: value,
                            child: Text(_statusLabel(value)),
                          ))
                      .toList(),
                  onChanged: (value) => setState(() => _status = value!),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _motivo,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Motivo'),
                  validator: (value) => value == null ||
                          value.trim().isEmpty ||
                          value.trim().length > 500
                      ? 'Informe o motivo (até 500 caracteres).'
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'local': _local.text.trim(),
              'condicao': _condicao,
              'status': _status,
              'motivo': _motivo.text.trim(),
            });
          },
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}

class _EquipmentTile extends StatelessWidget {
  const _EquipmentTile({
    required this.item,
    this.onEdit,
    this.onMove,
    this.onDelete,
  });

  final Equipment item;
  final VoidCallback? onEdit;
  final VoidCallback? onMove;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 15, right: 4),
        title: Text(
          item.nome,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Wrap(
            spacing: 6,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${item.tombamento} · ${item.categoria} · ${item.local}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
              _Badge(
                _conditionLabel(item.condicao),
                color: item.condicao == 'ruim'
                    ? const Color(0xFFF9E9E7)
                    : item.condicao == 'regular' ||
                            item.condicao == 'aceitavel'
                        ? const Color(0xFFFAF2DF)
                        : const Color(0xFFF0F1EE),
              ),
              _Badge(
                _statusLabel(item.status),
                color: item.status == 'ativo'
                    ? const Color(0xFFEDF5DF)
                    : const Color(0xFFF0F1EE),
              ),
            ],
          ),
        ),
        trailing: onEdit == null
            ? null
            : PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'edit') onEdit?.call();
                  if (action == 'move') onMove?.call();
                  if (action == 'delete') onDelete?.call();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'move', child: Text('Movimentar')),
                  PopupMenuItem(value: 'delete', child: Text('Excluir')),
                ],
              ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    this.caption,
  });

  final String label;
  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (caption != null)
              Text(
                caption!,
                style: const TextStyle(color: _muted, fontSize: 10),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, {required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: const TextStyle(fontSize: 10)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 45, horizontal: 18),
      child: Column(
        children: [
          const Icon(Icons.inventory_2_outlined, size: 40, color: _muted),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF879169),
          fontSize: 10,
          letterSpacing: 1,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F4),
        border: Border.all(color: const Color(0xFFF0CFcb)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFF873E37), fontSize: 12),
      ),
    );
  }
}

const _conditions = ['excelente', 'bom', 'aceitavel', 'regular', 'ruim'];
const _statuses = ['ativo', 'inativo'];

String _conditionLabel(String value) => switch (value) {
      'aceitavel' => 'Aceitável',
      'excelente' => 'Excelente',
      _ => '${value[0].toUpperCase()}${value.substring(1)}',
    };

String _statusLabel(String value) =>
    value == 'ativo' ? 'Ativo' : 'Inativo';
