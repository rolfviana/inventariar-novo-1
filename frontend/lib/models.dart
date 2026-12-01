class InventariarUser {
  const InventariarUser({
    required this.id,
    required this.email,
    required this.nome,
  });

  final String id;
  final String email;
  final String nome;

  factory InventariarUser.fromJson(Map<String, dynamic> json) {
    return InventariarUser(
      id: json['id'] as String,
      email: json['email'] as String,
      nome: json['nome'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'nome': nome,
      };
}

class Equipment {
  const Equipment({
    required this.id,
    required this.nome,
    required this.tombamento,
    required this.categoria,
    required this.local,
    required this.condicao,
    required this.status,
    required this.criadoEm,
  });

  final String id;
  final String nome;
  final String tombamento;
  final String categoria;
  final String local;
  final String condicao;
  final String status;
  final String criadoEm;

  factory Equipment.fromJson(Map<String, dynamic> json) {
    return Equipment(
      id: json['id'].toString(),
      nome: json['nome'] as String,
      tombamento: json['tombamento'] as String,
      categoria: json['categoria'] as String,
      local: json['local'] as String,
      condicao: json['condicao'] as String,
      status: json['status'] as String,
      criadoEm: json['criadoEm'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'nome': nome,
        'tombamento': tombamento,
        'categoria': categoria,
        'local': local,
        'condicao': condicao,
        'status': status,
      };
}
