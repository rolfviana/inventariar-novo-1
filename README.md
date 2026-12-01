# InventariAR

Projeto acadêmico de Rodolfo Viana e Yngride Gabrielle Nascimento Santos para controle de patrimônio, desenvolvido no contexto da atividade de Desenvolvimento Web e Banco de Dados.

A primeira versão visual foi criada no Lovable. A interface local foi migrada para Flutter e continua integrada à API Flask e ao PostgreSQL. Esta versão local não inclui todos os recursos da versão visual original, como câmera e realidade aumentada.

## Estrutura

- `backend/`: API REST em Flask e script PostgreSQL.
- `frontend/`: aplicativo multiplataforma Flutter, consumindo a API em JSON.
- `frontend/legacy/`: versão web anterior em HTML, CSS e JavaScript, preservada como referência.
- `docs/`: explicação complementar do projeto para estudo e apresentação.

O roteiro explicativo está em `docs/explicacao_inventariar.pdf`. Ele registra a equipe, explica a API e inclui capturas dos testes realizados no ambiente local.

## Requisitos

- Python 3.10 ou superior.
- PostgreSQL 14 ou superior.
- Nenhum serviço de autenticação externo é necessário; as contas ficam no PostgreSQL local.

## Configuração local

O aplicativo Flutter substitui a interface web anterior. O backend Flask/PostgreSQL continua responsável por autenticação, persistência e regras de negócio.

Instale o Flutter SDK. Na primeira execução, dentro de `frontend`, gere os alvos Web e Android e baixe as dependências (builds iOS exigem configurar o alvo iOS em um Mac):

```powershell
Set-Location frontend
flutter create --platforms=web,android .
flutter pub get
```

Inicie a API Flask seguindo as instruções abaixo e execute o app Flutter Web:

```powershell
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Para o emulador Android, use `http://10.0.2.2:5000` como endereço da API. Como o Flask escuta apenas `127.0.0.1` por padrão, para desenvolvimento no emulador inicie-o com `$env:FLASK_HOST = "0.0.0.0"` antes do comando de execução e limite o acesso à rede local/firewall. Inicie o app com `flutter run -d <id-do-dispositivo> --dart-define=API_BASE_URL=http://10.0.2.2:5000`. O Android pode exigir habilitar tráfego HTTP sem criptografia no manifesto nativo para desenvolvimento local; não mantenha essa permissão em builds de produção, que devem usar HTTPS. Para um aparelho físico, use o IP local do computador e a mesma configuração de host. CORS aplica-se ao Flutter Web; inclua a origem em `CORS_ORIGINS` se não usar a porta padrão. Não exponha a API publicamente sem HTTPS e controles de acesso apropriados.

O endereço da API padrão é `http://127.0.0.1:5000` e pode ser substituído em execução pelo argumento `--dart-define=API_BASE_URL=...`. O token de sessão é mantido localmente pelo aplicativo para restaurar o login; senhas não são armazenadas.

Crie o ambiente Python e instale as dependências do backend:

```powershell
py -m venv backend\.venv
backend\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
```

`backend/.env` é um arquivo local e não deve ser enviado ao GitHub. Não publique senhas, tokens ou URLs de conexão com credenciais.

## Banco de dados

Instale PostgreSQL 14+ e inicie o serviço local. Se o banco ainda não estiver configurado, o script pede a senha local de `postgres` sem mostrá-la, cria o banco `inventariar` quando necessário e aplica os scripts SQL. Se a conexão já estiver salva em `backend/.env`, ele usa essa conexão para instalar as atualizações sem pedir a senha novamente.

```powershell
backend\.venv\Scripts\python.exe backend\setup_local_db.py
```

O primeiro script cria o schema `inventariar`, as tabelas normalizadas, a view `vw_patrimonio`, as constraints e as procedures. O segundo adiciona o cadastro local de usuários. O configurador preserva os dados existentes e cria uma chave privada de sessão no arquivo local `.env`.

O endereço web do pgAdmin do IFRO é uma interface administrativa, não a conexão PostgreSQL consumida pela API. Para usar um banco remoto, o servidor precisa aceitar conexões de rede do computador da API; o servidor informado não aceitou conexão direta pela porta padrão durante a verificação. Por isso, para executar a aplicação neste computador, use o PostgreSQL local.

## API Flask

Depois de configurar o banco, inicie a API a partir da raiz do projeto:

```powershell
backend\.venv\Scripts\python.exe backend\run.py
```

O arquivo `backend/.env` é configurado pelo script de banco. Para Flutter Web, execute com `--web-port=8080`; a origem padrão `http://localhost:8080` já está permitida. Se escolher outra porta, inclua a origem correspondente em `CORS_ORIGINS`.

A API fica em `http://127.0.0.1:5000`. `GET /api/health` verifica o acesso ao banco. O cadastro e o login estão em `POST /api/auth/register` e `POST /api/auth/login`. As rotas de equipamentos exigem um token temporário emitido pela própria API.

## Testes automatizados

Na raiz do workspace:

```powershell
backend\.venv\Scripts\python.exe -m pytest tests -q
```

Esses testes verificam validações, tokens locais e respostas JSON sem alterar o banco de dados. Para conferir também a conexão real com PostgreSQL, consulte `/api/health`.

Para validar o aplicativo Flutter, dentro de `frontend`, execute `flutter analyze`. Para gerar a versão web de produção, use `flutter build web --dart-define=API_BASE_URL=https://seu-dominio-da-api`.

Para recriar o PDF explicativo, instale a dependência de documentação e execute:

```powershell
backend\.venv\Scripts\python.exe -m pip install -r docs\requirements.txt
backend\.venv\Scripts\python.exe docs\generate_explanation.py
```

### Endpoints principais

| Método | Endpoint | Uso |
|---|---|---|
| GET | `/api/health` | Verificar API e banco |
| POST | `/api/auth/register` | Criar conta local |
| POST | `/api/auth/login` | Entrar na conta local |
| GET | `/api/equipamentos` | Listar e pesquisar |
| GET | `/api/equipamentos/<id>` | Consultar um equipamento |
| POST | `/api/equipamentos` | Cadastrar |
| PUT / PATCH | `/api/equipamentos/<id>` | Atualizar |
| DELETE | `/api/equipamentos/<id>` | Excluir |
| POST | `/api/equipamentos/<id>/movimentacoes` | Registrar movimentação pela procedure |
| GET | `/api/equipamentos/<id>/movimentacoes` | Consultar histórico |
| GET | `/api/relatorios/patrimonio` | Agrupar patrimônio pela view |

O relatório pode ser testado pela API. A procedure `inventariar.gerar_relatorio` é um exercício de banco separado e não precisa ser chamada pela API, conforme o enunciado.

## Aplicativo Flutter

Execute o app dentro de `frontend` com `flutter run -d chrome` para Web ou selecione um dispositivo Android conectado. A tela de autenticação permite criar uma conta local ou entrar; as senhas são armazenadas no banco somente como hash. Gere builds com `flutter build web` ou `flutter build apk`. Para iOS, configure o alvo em um Mac com `flutter create --platforms=ios .` antes de usar `flutter build ios`.

## Testes manuais sugeridos

1. Abra `http://127.0.0.1:5000/api/health` e confirme a resposta JSON `{"status":"ok","fonte":"PostgreSQL"}`.
2. Entre na interface e confira se a lista carrega do PostgreSQL.
3. Crie um equipamento com `POST /api/equipamentos`.
4. Pesquise e consulte o registro com `GET`.
5. Edite o registro com `PUT` e depois registre uma movimentação.
6. Confira a view/relatório em `GET /api/relatorios/patrimonio`.
7. Teste tombamento duplicado e valores inválidos; a API deve responder com erro JSON, sem salvar a operação.

## Requisitos da atividade

| Requisito | Onde está | Como explicar/verificar |
|---|---|---|
| Flask e mensagens JSON | `backend/inventariar/` | Iniciar com `python run.py` e testar no navegador ou Postman |
| PK, FK e normalização | `backend/sql/001_schema.sql` | Ver tabelas de categorias, locais, equipamentos e movimentações |
| Pelo menos três `CHECK` | `backend/sql/001_schema.sql` | Conferir tombamento/nome, status, condição e motivo |
| Procedure utilizada pela API | `registrar_movimentacao` e rota de movimentação | Comparar o local/status antes e depois do `POST` |
| View com `JOIN` e procedure de relatório | `vw_patrimonio` e `gerar_relatorio` | Executar os comandos de exemplo comentados no SQL |
| CRUD e relatório | `backend/inventariar/routes.py` | Fazer os testes manuais listados acima |
| Configuração centralizada | `backend/.env.example` e `--dart-define=API_BASE_URL=...` | Configurar localmente sem versionar valores de ambiente |
| Integração Flutter | `frontend/lib/` | Executar o app e observar os pedidos JSON à API Flask |

As telas locais foram simplificadas para facilitar o estudo: login, visão geral, listagem/pesquisa, cadastro, edição, exclusão e movimentação. Recursos de câmera e realidade aumentada da versão visual original não foram reconstruídos.
