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
  - Tabela detalhada completa por participante.
- **Padrões Temporais**:
  - **Mapa de calor (Heatmap)** Dia da Semana × Hora do Dia.
  - Distribuição por hora do dia (0h–23h) e por dia da semana (Seg–Dom).
- **Conteúdo**:
  - Histograma de distribuição de tamanho das mensagens.
  - Ranking de palavras mais frequentes (removendo *stopwords* PT/EN).
  - Emojis mais usados, domínios/links mais compartilhados e tipos de mídia.
- **Filtros dinâmicos**: filtre todas as estatísticas por intervalo de datas, conjunto específico de participantes e inclusão/exclusão de mídias no tamanho médio.

## Sobre o Formato de Exportação do WhatsApp

O WhatsApp **não publica uma especificação oficial formal** do formato `.txt` exportado. Na prática, o formato segue convenções estáveis por plataforma e idioma do dispositivo:

- **Android**: arquivo `.txt` (ex.: `WhatsApp Chat with <Nome>.txt`, podendo estar na raiz ou dentro de subpasta no `.zip`), linhas no padrão `DATA, HORA - Remetente: Mensagem`.
- **iOS**: arquivo `.zip` contendo `_chat.txt`, linhas no padrão `[DATA, HORA:SEGUNDOS] Remetente: Mensagem`, frequentemente com marcas Unicode invisíveis (`U+200E`, `U+202F`, BOM).
- **Variações tratadas pelo parser**:
  - Detecção automática de ordem de data (`DD/MM/AA`, `MM/DD/AA`, `AAAA-MM-DD`) com opção de ajuste manual nas Configurações.
  - Relógio 24h e 12h (`AM`/`PM`, `a. m.`/`p. m.`).
  - Mensagens multilinha, avisos de sistema (sem remetente), mensagens editadas (`<This message was edited>` / `<Mensagem editada>`), mensagens apagadas e mídias ocultas/anexadas.

## Verificação de Atualizações (GitHub Releases)

Por padrão, o aplicativo consulta as releases de `joaopedrov0/stats-whatsapp` (`AppConfig.defaultGithubRepo` em `lib/core/config/app_config.dart`). Também é possível apontar para outro repositório diretamente em **Configurações → Repositório GitHub**.

O serviço consulta exclusivamente `https://api.github.com/repos/{owner}/{repo}/releases/latest` e compara a tag semântica (`v0.x.y`) com a versão instalada.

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
