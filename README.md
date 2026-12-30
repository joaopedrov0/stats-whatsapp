# WhatsApp Stats

Aplicativo Flutter **100% offline** para análise estatística de conversas exportadas do WhatsApp (`.zip` ou `.txt`, Android e iOS).

A única funcionalidade que utiliza internet é a verificação opcional de novas versões nas **GitHub Releases**. Todo o descompactamento, parsing e cálculo de métricas acontece localmente no dispositivo (em Isolates do Dart).

## Estatísticas e Gráficos Disponíveis

- **Visão Geral**: total de mensagens (texto, mídia, sistema), participantes ativos, média por dia ativo, tamanho médio e mediana (em caracteres e palavras), maior sequência de dias ativos (*streak*), mensagens editadas e apagadas, links, emojis e destaques da conversa.
- **Frequência no Tempo**:
  - Frequência total de mensagens do grupo (**por dia**, **por semana** ou **por mês**).
  - Frequência de mensagens **por pessoa** (múltiplas linhas coloridas no mesmo gráfico, uma por participante, com seleção rápida de Top 5 / Top 10 e chips individuais).
- **Participantes**:
  - Gráfico de **tamanho médio das mensagens por pessoa** (alternável entre caracteres e palavras).
  - Quem mais inicia conversas (após 4h+ de silêncio) e **tempo médio de resposta**.
  - **Duplas Inseparáveis** (pares que mais trocam respostas), **Risômetro** (ranking de risadas e dia mais engraçado), **Detector de Monólogos & Vácuo**, **Top 5 falas mais frequentes por usuário** e **Top 5 palavras-assinatura (TF-IDF)** por pessoa.
  - Tabela detalhada completa por participante.
- **WhatsApp Wrapped (Modo Stories + Exportação PNG e MP4 offline)**:
  - Experiência interativa 9:16 com **1 ideia por story** (duração padrão de 10 segundos por story, e 5 segundos por revelação no Top 5 Duplas Inseparáveis): Abertura, Grandes Números, Top Participantes, Linha do Tempo, **Mapa de Calor**, Hábitos, **Maior Mensagem (com quebra de linha)**, Prêmios, **Ranking de Tempo Médio de Resposta (até 10 pessoas)**, **Top 5 Duplas Inseparáveis (revelação do 5º ao 1º)**, **Ranking de Risômetros**, **Ranking de Monólogos**, **Vocabulário Único (até 5 termos exclusivos por usuário)**, **Top 5 Falas Mais Frequentes para TODOS os usuários (paginado)** e Encerramento.
  - Motion design com ícones vetoriais reais, **5 temas visuais** (*Neon Pulse*, *Vaporwave*, *WhatsApp Clássico*, *Minimalista Claro*, *Cyberpunk*), **anonimização em 1 clique** (*Nomes reais*, *Anônimo* ou *Iniciais*) e botão para **ignorar usuários/bots** (como `Meta AI`).
  - **Trilha sonora contínua 100% offline** sintetizada em Dart puro (*Neon Pulse* 116 BPM e *Lo-Fi Chill* 88 BPM) com loop contínuo sem cortes ou áudio local (`.mp3`/`.wav`/`.m4a`).
  - Exportação de **cards PNG (1080×1920)** e **vídeo MP4 com áudio** (FFmpeg no Desktop e `MediaCodec` nativo no Android).
- **Biblioteca Local Offline**: cada conversa importada é salva localmente em formato compactado (`gzip`) para reabrir em 1 clique sem precisar reimportar o arquivo.
- **Padrões Temporais**:
  - **Mapa de calor (Heatmap)** Dia da Semana × Hora do Dia.
  - Distribuição por hora do dia (0h–23h) e por dia da semana (Seg–Dom).
- **Conteúdo**:
  - Histograma de distribuição de tamanho das mensagens.
  - Ranking de palavras mais frequentes (removendo *stopwords* PT/EN).
  - Emojis mais usados, domínios/links mais compartilhados e tipos de mídia.
- **Filtros dinâmicos**: filtre todas as estatísticas por intervalo de datas (com **seletor rápido de ano em 1 clique** para conversas multi-ano), conjunto específico de participantes, **lista de usuários ignorados (ex.: bots como Meta AI)**, **renomeação/unificação de usuários** (salva localmente por conversa) e inclusão/exclusão de mídias no tamanho médio.

## Sobre o Formato de Exportação do WhatsApp

O WhatsApp **não publica uma especificação oficial formal** do formato `.txt` exportado. Na prática, o formato segue convenções estáveis por plataforma e idioma do dispositivo:

- **Android**: arquivo `.txt` (ex.: `WhatsApp Chat with <Nome>.txt`, podendo estar na raiz ou dentro de subpasta no `.zip`), linhas no padrão `DATA, HORA - Remetente: Mensagem`.
- **iOS**: arquivo `.zip` contendo `_chat.txt`, linhas no padrão `[DATA, HORA:SEGUNDOS] Remetente: Mensagem`, frequentemente com marcas Unicode invisíveis (`U+200E`, `U+202F`, BOM).
- **Variações tratadas pelo parser**:
  - Detecção automática de ordem de data (`DD/MM/AA`, `MM/DD/AA`, `AAAA-MM-DD`) com opção de ajuste manual nas Configurações.
  - Relógio 24h e 12h (`AM`/`PM`, `a. m.`/`p. m.`).
  - Mensagens multilinha, avisos de sistema (sem remetente), mensagens editadas (`<This message was edited>` / `<Mensagem editada>`), mensagens apagadas e mídias ocultas/anexadas.

## Verificação e Atualização Automática (GitHub Releases)

Por padrão, o aplicativo consulta automaticamente as releases de `joaopedrov0/stats-whatsapp` (`AppConfig.defaultGithubRepo` em `lib/core/config/app_config.dart`) ao abrir o app. Quando encontra uma nova versão, exibe um aviso e — **somente após confirmação do usuário** — baixa e inicia a instalação automaticamente (instalador nativo de APK no Android via `FileProvider` e auto-atualização do pacote no Windows). Também é possível apontar para outro repositório diretamente em **Configurações → Repositório GitHub**.

O serviço consulta exclusivamente `https://api.github.com/repos/{owner}/{repo}/releases/latest` e compara a tag semântica (`v0.x.y`) com a versão instalada. Os APKs de release do GitHub Actions são assinados com chave persistente para permitir atualização direta por cima da versão anterior (a partir da `v0.3.0`).

## Como Executar e Testar

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Builds de release:

```bash
flutter build windows
flutter build apk --release
```
