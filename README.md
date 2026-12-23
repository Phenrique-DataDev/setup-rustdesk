# setup-rustdesk

[![CI](https://github.com/Phenrique-DataDev/setup-rustdesk/actions/workflows/ci.yml/badge.svg)](https://github.com/Phenrique-DataDev/setup-rustdesk/actions/workflows/ci.yml)

Configura a stack de acesso remoto no Windows — [RustDesk](https://rustdesk.com) para o
transporte e [Herdr](https://herdr.dev) para o terminal — incluindo o uso da função
**Terminal com a tela bloqueada**, que é onde a configuração padrão costuma falhar.

Clone, rode um comando, e a máquina fica pronta: instalação dos dois, configuração das
**duas** configs do RustDesk, watchdog, servidor do Herdr subindo no logon e verificação
automatizada de tudo.

O escopo é o **acesso remoto de ponta a ponta**, não apenas o RustDesk. O RustDesk entrega
o transporte; o Herdr é o que mantém o trabalho vivo quando a conexão cai. `-All` cobre os
dois. Veja [O terminal dentro da sessão](#o-terminal-dentro-da-sessão-herdr).

---

## Início rápido

> **É um Mac?** Veja [`docs/macos.md`](docs/macos.md). O resto deste README é sobre Windows.

> **Nunca abriu o PowerShell?** Comece pelo [tutorial passo a passo](docs/TUTORIAL.md):
> mesmo resultado, sem assumir Git, terminal ou linha de comando.

```powershell
git clone https://github.com/Phenrique-DataDev/setup-rustdesk.git
cd setup-rustdesk

# 1. Ver o estado atual (não altera nada, não precisa de Administrador)
.\Setup.ps1

# 2. Setup completo, já com a senha — PowerShell como Administrador
.\Setup.ps1 -All -Password (Read-Host -AsSecureString 'senha')
```

O número de passos é calculado conforme as opções e o hardware: o passo de energia só aparece
em notebook, o da senha só aparece quando `-Password` é usado, e o do
[privacy mode](#privacy-mode-ligado-por-padrão) sai com `-SkipPrivacy`. Com a senha fornecida,
o setup termina sem passo manual pendente. Sem `-Password`, ele roda igual mas termina
apontando que a senha falta — veja abaixo.

Se o Windows bloquear a execução dos scripts:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force   # vale só para esta janela
```

Depois rode os comandos acima normalmente. Não use `powershell.exe -File .\Setup.ps1` com
`-Password`: com `-File` os argumentos chegam como texto, e `-Password` só aceita
`SecureString`, então o setup para antes do primeiro passo.

### A senha permanente

Com a tela bloqueada quem autentica é o serviço, e sem senha gravada a conexão falha mesmo
com todas as opções corretas. Nenhum script inventa a sua senha: ou você passa `-Password`,
ou o setup termina com `[FALHA] senha ... gravada` — o que é esperado, não é bug.

Três rotas, com trade-off diferente:

| Rota | Comando | Exposição do segredo |
|---|---|---|
| **No setup** (fluxo padrão) | `.\Setup.ps1 -All -Password (Read-Host -AsSecureString 'senha')` | breve, na linha de comando do processo |
| **UI** (exposição zero) | RustDesk → **Senha** | nenhuma |
| **Avulsa** (trocar depois) | `.\scripts\Set-RustDeskPassword.ps1` | breve, na linha de comando do processo |

Os scripts recusam senha com menos de 8 caracteres, e o `Setup.ps1` faz isso antes do primeiro
passo.

O script pergunta a senha **sem eco**, nunca a escreve em disco, log ou histórico do
PowerShell, e aplica via `rustdesk --password` — que grava por IPC, o mesmo caminho da UI,
então os **dois** perfis ficam sincronizados. Exige Administrador.

A ressalva honesta: `--password` recebe o segredo como argumento, e argumentos são visíveis
a outros processos (`Win32_Process.CommandLine`) enquanto o processo roda. A janela é curta
e o RustDesk não expõe API alternativa, mas se você quer exposição zero, use a UI. (A
verificação deste repositório **redige** `--password` e `--set-unlock-pin` antes de imprimir
linhas de comando, para não vazar num log de execução.)

Depois, rode `.\Setup.ps1` de novo como Administrador para conferir também o perfil do
serviço. A verificação avisa explicitamente quando é só a senha que falta.

Editar o `RustDesk.toml` na mão **não** funciona: ele guarda hash e salt, não a senha.

---

## Workflow operacional recomendado

Depois da instalação, valide o caminho completo antes de confiar a máquina a um trabalho longo:

1. Rode `.\Setup.ps1` como Administrador e confirme que não há falhas.
2. De outro dispositivo, conecte com a máquina desbloqueada e abra o Terminal do RustDesk.
3. Inicie ou reate o Herdr e confirme que os agentes e panes aparecem.
4. Na máquina remota, pressione `Win+L` e conecte novamente. A área de trabalho e o Terminal
   devem continuar acessíveis com a tela bloqueada.
5. No Terminal, crie ou reate uma sessão do Herdr e inicie um trabalho pequeno de teste.
6. Desconecte o cliente, espere alguns segundos, reconecte e confirme que o processo continua.
7. Para trabalhos longos, mantenha a sessão do Windows conectada: bloqueio de tela é suportado;
   logoff, reboot e shutdown encerram o `herdr server` e os processos dele.

Esse teste manual com `Win+L` e outro dispositivo é obrigatório para confirmar o cenário
principal. A verificação automática confirma arquivos, serviços, tarefas e opções, mas não
prova uma conexão remota real com a tela bloqueada.

---

## O problema que este repositório resolve

O RustDesk no Windows mantém **duas configurações independentes**:

| Config | Caminho | Quando vale |
|---|---|---|
| Usuário | `%APPDATA%\RustDesk\config\RustDesk2.toml` | Tela desbloqueada, sessão ativa |
| Serviço | `C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml` | **Tela bloqueada** ou ninguém logado |

Com a tela desbloqueada, quem atende a conexão é o processo da sessão interativa. Com a
tela **bloqueada**, quem atende é o serviço — e ele lê a própria config.

Editar o `.toml` na mão **não sincroniza as duas** (a sincronia acontece via IPC,
disparada pela UI). O resultado clássico: tudo funciona com a máquina desbloqueada e
falha com ela bloqueada, sem mensagem de erro que explique por quê.

Este repositório escreve nos dois arquivos e valida os dois.

---

## Comandos

| Comando | O que faz | Admin |
|---|---|---|
| `.\Setup.ps1` | Só verifica. Não altera nada. | não |
| `.\Setup.ps1 -All` | RustDesk + watchdog + energia* + Herdr + privacy mode + verifica | **sim** |
| `.\Setup.ps1 -Install` | Instala o RustDesk e registra o serviço | **sim** |
| `.\Setup.ps1 -Configure` | Reaplica as opções nas duas configs do RustDesk | **sim** |
| `.\Setup.ps1 -Watchdog` | Instala o watchdog e a tarefa agendada | **sim** |
| `.\Setup.ps1 -Power` | Energia para notebook: tampa, suspensão, rede, daemon | **sim** |
| `.\Setup.ps1 -Herdr` | Instala o Herdr, aplica a config e põe o servidor no logon | não |
| `.\Setup.ps1 -Privacy` | Liga o privacy mode por padrão nas conexões que partem desta máquina | não |
| `.\Setup.ps1 -HerdrApp` | **Opcional, fora do `-All`**: instala o Herdr app (janela) e o `hc`, confere as assinaturas e desliga a telemetria | não |
| `.\scripts\Set-RustDeskPassword.ps1` | Define a senha permanente (sem eco) | **sim** |
| `.\scripts\Get-PowerDiagnostics.ps1` | Coleta o estado de energia num relatório em `diagnostics\`. Não altera nada. | não\*\* |
| `.\scripts\Show-NetworkCheck.ps1` | Página no navegador com o botão *Verificar rede*. Não altera nada. | não |
| `.\scripts\Enable-PrivacyMode.ps1 -PeerId <id>` | Liga o privacy mode só para um host. Roda na máquina que **controla**. | não |
| [`docs/NETWORK-DIAGNOSTICS.md`](docs/NETWORK-DIAGNOSTICS.md) | Guia para gerar diagnóstico completo de rede, firewall e portas efêmeras. | não |
| `.\scripts\Install-AwakeGuard.ps1 -Uninstall` | Remove o daemon de energia | **sim** |
| `.\Setup.ps1 -Test -ShowLogs` | Verifica e mostra os logs recentes | não* |
| `.\tests\RustDeskToml.Tests.ps1` | Testes da biblioteca (em arquivos temporários) | não |
| `.\tests\Test-Syntax.ps1` | Parser em todos os `.ps1` + checagem de ASCII | não |
| `.\tests\Power.Harness.ps1` | Executa o passo de energia contra um `powercfg` falso | não |

\* o passo de energia só entra quando a máquina **tem bateria**; em desktop é pulado.
Use `-SkipPower` para desligá-lo num notebook.

\*\* o coletor roda sem elevação, mas o log do serviço e as tarefas de SYSTEM ficam
ilegíveis — ele avisa em vez de reportar ausência como se fosse fato.

\* a verificação roda sem elevação, mas as checagens da config do serviço aparecem como
`[AVISO] requer Administrador` — o diretório é protegido. A parte do Herdr mora no perfil
do usuário e é verificada por completo sem elevação.

Opções úteis: `-IntervalMinutes 5` (frequência do watchdog), `-SkipPower`, `-SkipPrivacy`, `-ConfigFile caminho.psd1`
(RustDesk), `-HerdrConfigFile caminho.psd1`, `-SkipHerdrInstall` (só configura um Herdr já
instalado), `-StartupTimeoutSeconds 30` (prazo para confirmar o servidor do Herdr) e
`-StartupPollMilliseconds 500` (intervalo entre consultas durante essa confirmação).

O passo do Herdr **não** eleva: ele instala no perfil do usuário e registra uma tarefa do
próprio usuário. Rodar `-All` como Administrador funciona porque o UAC eleva o *mesmo*
usuário — mas "executar como outro usuário administrador" instalaria o Herdr no perfil
errado.

---

## Personalizando

São cinco arquivos de configuração, e a diferença entre eles não é cosmética:

| Arquivo | Governa | Vai parar em |
|---|---|---|
| `config/default.psd1` | opções do RustDesk | `RustDesk2.toml` (as duas) |
| `config/local.psd1` | opções de `LocalConfig` | `RustDesk_local.toml` (as duas) |
| `config/version.psd1` | versão fixada e hash do `.msi` | nada — é lido na instalação |
| `config/herdr.psd1` | opções do Herdr | `config.toml` do Herdr |
| `config/power.psd1` | energia em notebook | plano de energia do Windows e daemon `RustDeskAwake` |

**`default.psd1` e `local.psd1` não são intercambiáveis.** O RustDesk lê `RustDesk2.toml`
por `Config` e `RustDesk_local.toml` por `LocalConfig`; uma chave escrita no arquivo errado é
ignorada em silêncio, sem erro nenhum. `enable-check-update` é uma dessas — só vale no
`RustDesk_local.toml`. O `RustDesk.toml` (sem sufixo) não é nenhuma das duas: guarda id,
senha e chaves, não tem `[options]`, e o que se escreve ali some quando o RustDesk o regrava.

Para mudar sem sujar o repositório:

```powershell
Copy-Item config\default.psd1 config\custom.psd1
notepad config\custom.psd1
.\Setup.ps1 -Configure
```

`custom.psd1` tem precedência automática e está no `.gitignore`.

### Opções que importam para a tela bloqueada

| Chave | Valor | Por quê |
|---|---|---|
| `enable-terminal` | `Y` | Habilita a função Terminal (RustDesk 1.4.0+). Explícito para não depender do default, que muda entre versões. |
| `verification-method` | `use-permanent-password` | Autenticação por senha, sem depender de alguém clicar "aceitar" — impossível com a tela bloqueada. |
| `approve-mode` | `password` | Idem. |
| `stop-service` | `N` | `Y` aqui desliga o acesso remoto inteiro. O watchdog também vigia esta chave, na config do serviço. |

`allow-logon-screen-password` saiu desta lista e do `default.psd1`: no cliente oficial ela não
tem efeito. O RustDesk 1.5.5 só a lê das opções embutidas de um cliente personalizado
(`get_builtin_option`), nunca do `RustDesk2.toml`, e ela só pesaria com `approve-mode = 'click'`.
O que libera a senha na tela bloqueada é `approve-mode = 'password'` com a senha permanente
gravada. Uma linha antiga dela no `.toml` é inofensiva.

### Conexão direta: o que dá para fazer contra a demora de ~10 s

Por padrão **toda** conexão passa pelo servidor de rendezvous público. O RustDesk tenta
furar o NAT e, quando não consegue, espera o timeout antes de pedir relay. Nos logs desta
máquina, em agosto de 2026, o padrão se repetia:

```
00:11:03  Punch tcp hole to <peer>:1531
00:11:04  Failed to connect                       ← o P2P morre em 0,3 s
00:11:14  create_relay requested ... ovh-da1      ← relay só 10 s depois
```

Esses ~10 segundos de "carregando" são o **timeout do punch**, não lentidão do relay. Ele é
calculado por **quem conecta**, a partir do tipo de NAT dos dois lados e do histórico de
falhas daquele peer — por isso o mesmo host pode abrir rápido para um cliente e devagar para
outro. Em 2026-09-24, duas conexões vindas de uma rede externa abriram **direto, por TCP
punch, em ~0,6 s**, sem relay:

```
14:03:04.015  Punch tcp hole to <peer>:61715
14:03:04.591  #1706 Connection opened from <peer>:61715.   ← sem create_relay
```

A única opção que pula o timeout é `force-always-relay` (*Sempre conectar via relay*),
por peer, no cliente. Ela **não** é recomendada aqui: troca um P2P que funciona por relay
público, mais distante e compartilhado. O que a configuração do host pode fazer é abrir um
caminho que não passa por lá:

| Chave | Valor | Por quê |
|---|---|---|
| `direct-server` | `Y` | Aceita conexão direta por IP. Quem conecta digita o IP em vez do ID: sem rendezvous, sem punch, sem relay. |
| `direct-access-port` | `21118` | Porta dessa conexão direta (padrão do RustDesk). |
| `enable-lan-discovery` | `Y` | A máquina aparece sozinha na aba de descoberta dos clientes da mesma rede. |
| `disable-udp` | `N` | Mantém UDP disponível para registro, NAT traversal e conexão direta. |
| `allow-insecure-tls-fallback` | `N` | Não aceita fallback TLS inseguro se uma rede intermediária interferir na conexão. |

O ID continua funcionando: isto **adiciona** um caminho, não substitui o existente.

As três opções de punch valem para **quem conecta**, não para a máquina acessada: na 1.5.5 só
o lado cliente as consulta (`src/client.rs`). Aplicar este repo só no host não acelera as
conexões que chegam nele; elas contam quando esta máquina controla outra.

| Chave | Valor | Por quê |
|---|---|---|
| `enable-tcp-punch` | `Y` | Tenta atravessar NAT por TCP antes de usar relay. |
| `enable-udp-punch` | `Y` | Tenta atravessar NAT por UDP, normalmente o caminho mais eficiente. |
| `enable-ipv6-punch` | `Y` | Usa IPv6 quando disponível, evitando NAT e reduzindo a demora de abertura. |

O `Y` explícito pesa com servidor próprio: ali, UDP e IPv6 ausentes equivalem a `N`.

As opções de punch ficam em `config/local.psd1` porque pertencem ao `LocalConfig`
(`RustDesk_local.toml`); `disable-udp` e `allow-insecure-tls-fallback` ficam em
`config/default.psd1` porque o RustDesk as lê do `Config`. Nenhuma delas força conexão direta
nem desliga o relay: se o NAT, o firewall ou a rede não permitirem P2P, o RustDesk continua
usando relay como fallback.

- **Por IP a sessão vai sem cifra** do RustDesk e sem conferir a identidade da máquina, inclusive o
  que se digita no Terminal. Use só em rede de confiança; fora dela, conecte pelo ID.
- **Mesma rede:** resolvido, e confirmado na prática — pelo IP local a sessão abre
  visivelmente mais rápido (validado em 2026-08-10).
- **Pela internet:** exige encaminhar a porta `21118/TCP` no roteador para esta máquina.
  Não há configuração do RustDesk que substitua o port forward. **Na máquina de referência
  isso foi descartado por decisão** — não se mexe em portas do roteador aqui, então a espera
  de ~10 s continua valendo para conexões de fora.

Ligar `direct-server` **não interfere** no caminho autenticado pelo serviço: a conexão com a
tela bloqueada foi revalidada com essas opções ativas e segue funcionando.

Sobra o **IPv6**, que é o caminho mais promissor de todos justamente por não ter NAT: com
IPv6 nos dois lados não há o que furar, e o timeout do punch deixa de existir. Esta máquina
tem IPv6 global funcional — o que faltava era o serviço enxergá-lo, e isso o watchdog agora
corrige (veja acima). Não depende do roteador.

Fora isso, resta hospedar `hbbs`/`hbbr` próprios, o que também tiraria o `rs-ny` — a
~188 ms daqui.

#### O firewall do host decide se existe P2P

Tudo acima pressupõe que a conexão consegue **entrar** no host. O TCP punch e o acesso direto
dependem de uma regra de entrada liberando o `rustdesk.exe`. Sem ela, nada dá erro: o P2P morre
em silêncio no firewall e **toda** sessão cai no relay. Ela passa a demorar mais para abrir e
leva o atraso de ida e volta até o servidor de relay em cada quadro.

O instalador `.exe` cria a regra `RustDesk Service`. Nada garante que o `.msi`, uma política
ou um antivírus a mantenham. E ela precisa valer também no perfil **Público**, que é onde um
notebook fica num Wi-Fi de fora. Por isso:

- a verificação exige entrada liberada em todos os perfis em que o firewall está ligado;
- `-Configure` cria a regra que faltar, com o mesmo nome da do instalador, para a
  desinstalação do RustDesk removê-la junto;
- o watchdog a recria se ela sumir.

Uma regra **Block** para o RustDesk vence qualquer Allow. Ela é apontada na verificação e no
`watchdog.log`, mas não é removida: alguém a colocou lá.

### Fluidez durante a sessão: o que depende de quem e do quê

Com a sessão aberta, a qualidade é ajustada sozinha. O host mede o atraso a cada segundo
e, quando ele sobe **150 ms acima do normal daquela conexão**, baixa quadros por segundo e taxa de
bits até o atraso voltar. Um relay distante, com atraso alto mas constante, não é punido.
Isso é o controle automático de taxa (`enable-abr`). O que o repositório fixa no host:

| Chave | Valor | Por quê |
|---|---|---|
| `enable-abr` | `Y` | Controle automático de taxa. Já é o padrão; fica explícito para não depender do padrão de versões futuras. |
| `enable-hwcodec` | `Y` | Codificação pela placa de vídeo quando os dois lados suportam. Idem: padrão, gravado explícito. |
| `allow-remove-wallpaper` | `Y` | Tira o papel de parede enquanto há sessão e devolve ao fim. O fundo é a parte mais cara de transmitir: sem ele cai o volume ao abrir a sessão e ao arrastar janelas, o que pesa mais no relay e com upload disputado. O padrão do RustDesk é desligado. |

O custo do último é visível: quem estiver na frente da máquina vê a área de trabalho sem
fundo durante a sessão. Para manter o fundo, ponha `'allow-remove-wallpaper' = 'N'` no
`config/custom.psd1`. Manter a máquina acordada durante sessões recebidas já vem ligado por
padrão (`keep-awake-during-incoming-sessions`); o que isso muda num notebook está em
[Notebooks](#notebooks-bateria-tampa-fechada-e-volta-do-ocioso).

O resto é escolhido por **quem conecta**, na barra da sessão, e não pela config do host:

| Onde | O quê | Para estabilidade |
|---|---|---|
| Qualidade da imagem | *Boa qualidade de imagem* / *Balanceada* / *Otimizar tempo de resposta* | *Balanceada* segura melhor em rede instável; *Otimizar tempo de resposta* sacrifica nitidez |
| Codec | *Automático* / VP8 / VP9 / AV1 / H.264 / H.265 | *Automático*: negocia o de hardware quando os dois lados têm. Acessando um Mac, veja [`docs/macos.md`](docs/macos.md#conexão-mais-rápida) |
| Monitor de qualidade | *Exibir monitor de qualidade* | Mostra atraso, FPS e taxa ao vivo — é como saber se o gargalo é a rede |

Duas causas de sessão "travando" que nenhuma opção do RustDesk resolve, e que a verificação
e o diagnóstico passam a mostrar:

- **Upload saturado no host.** A imagem sai pelo upload da máquina acessada. Um cliente de
  torrent, um backup ou uma sincronização de nuvem enchendo o upload fazem o atraso subir mais
  de 150 ms acima do normal, e o controle de taxa derruba a qualidade da sessão. Nesse caso, limite o upload do
  outro programa; o RustDesk não tem como passar na frente dele.
- **Portas efêmeras esgotadas.** Quando algum programa ocupa as ~16 mil portas dinâmicas, o
  Windows registra `Tcpip` 4266 (UDP) ou 4231 (TCP). Enquanto dura, o RustDesk não abre o
  socket de registro nem conexão nova, e a máquina parece offline. A verificação avisa se
  isso aconteceu nos últimos 7 dias. O culpado é quem tinha mais sockets **naquele
  momento**, e o diagnóstico lista os maiores de agora.

Um DNS secundário não ajuda nos casos observados: as falhas de DNS nos logs coincidiam com a
rede inteira caindo (`NetworkProfile` 10001), não com o servidor de DNS parado.

### Privacy mode: ligado por padrão

O privacy mode (a tela física do host fica preta durante a sessão) é **pedido pelo cliente**.
Depois do primeiro quadro de vídeo, o cliente envia `TogglePrivacyMode{on: true, impl_key}` ao
host se a config do peer tiver `privacy_mode = true` (`send_toggle_privacy_mode_msg`, em
`src/client/io_loop.rs`, conferido na 1.5.0). **Nenhuma opção do host liga o modo sozinha**,
então ser padrão deste projeto exige configurar os dois lados:

| Onde | Arquivo | Chave | Papel | Quem grava |
|---|---|---|---|---|
| **Host** | `RustDesk2.toml` | `enable-privacy-mode = 'Y'` | Permissão. Ausente também permite; só `N` bloqueia. | `-Configure` |
| Máquina que **controla** | `%APPDATA%\RustDesk\config\RustDesk_default.toml` | `[options]` `privacy_mode = 'Y'` | Padrão para peers **sem** a chave. | `-Privacy` |
| Máquina que **controla** | `%APPDATA%\RustDesk\config\peers\<id>.toml` | `privacy_mode = true` (no topo, fora de seção) | Por peer. Prevalece sobre o padrão. | `-Privacy` |
| Máquina que **controla** | o mesmo `peers\<id>.toml` | `[options]` `privacy-mode-impl-key` | Qual modo pedir: `privacy_mode_impl_exclude_from_capture`. | `-Privacy` |

`.\Setup.ps1 -All` já faz tudo isso; `-SkipPrivacy` deixa o passo de cliente de fora. Só a
parte do cliente, sem Administrador:

```powershell
.\Setup.ps1 -Privacy                                   # padrão + todos os peers conhecidos
.\scripts\Enable-PrivacyMode.ps1 -WhatIf               # simula
.\scripts\Enable-PrivacyMode.ps1 -PeerId '123 456 789' # só um peer, com ou sem espaços
.\scripts\Enable-PrivacyMode.ps1 -Disable              # desliga padrão e peers
```

Num **celular** ou em outra máquina sem este repo, o mesmo padrão fica na interface: *Display >
Other default options > Privacy mode*. Peer que já conectou não é afetado por ela (ver abaixo).

**Por que três chaves no cliente, e não só o padrão:**

- **O padrão só vale para peer sem a chave.** Toda sessão grava `privacy_mode` no
  `peers\<id>.toml`, normalmente `false`. Um peer que já conectou nunca volta a ler o padrão,
  por isso o script grava também nos peers conhecidos.
- **Sem `privacy-mode-impl-key` o cliente pede com chave vazia.** O host usa o modo padrão dele,
  mas devolve a chave vazia, e o cliente salva `privacy_mode_impl_mag`. Num host com *Mode 1* e
  *Mode 2* a barra só marca o item cuja chave bate: nenhum aparece ligado e o modo não desliga por
  ali. Por isso a primeira sessão de um peer **novo** deixa essa chave errada, e vale rodar
  `-Privacy` de novo depois dela.

**Por que o Mode 1:** ele não usa driver e é o padrão do RustDesk do Windows 10 2004 em diante. O
Mode 2 troca a topologia de vídeo por um monitor virtual. Host sem essa chave, como um macOS, cai
no modo padrão dele.

**O que muda com o modo ligado:**

- **Teclado e mouse físicos do host ficam bloqueados.** `Ctrl+P`, na própria máquina, desliga o
  modo; o host também o desfaz ao fechar a conexão.
- **Uma segunda sessão de área de trabalho é recusada** (*Someone turns on privacy mode, exit*).
  Terminal, transferência de arquivos e túnel seguem entrando.
- **Sessão só de Terminal não liga o modo:** o pedido sai no primeiro quadro de vídeo.

**O padrão não se defende sozinho.** Qualquer recusa grava `privacy_mode = false` no peer: host
sem permissão, falha ao abrir (por exemplo, sem ninguém logado no host) ou desligar pela barra. A
partir daí aquele peer não pede mais, e o padrão não o recupera. A verificação conta os peers
nesse estado; `.\Setup.ps1 -Privacy` religa.

O script não muda uma sessão aberta: o pedido sai uma vez, na abertura. Ele pula o peer quando
acha sessão aberta (`-Force` ignora), mas só enxerga as abertas por linha de comando; as abertas
pela interface ficam no processo principal, sem o ID na linha de comando. Feche a sessão antes.

A chave da documentação do RustDesk (`privacy-mode=Y`, com hífen) **não é a que o código lê**: o
`UserDefaultConfig` lê `privacy_mode`, com underscore, e só `Y` liga. Com hífen a opção é
ignorada em silêncio.

Para ver se o pedido chegou, leia o log do serviço do host
(`C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\log\server\`, exige
Administrador). `Option update: ... privacy_mode: NotSet` na abertura significa que o cliente
**não pediu**; `Change permission privacy_mode -> true/false` é só o interruptor de permissão do
painel de conexão do host, não o modo ligado.

### Versão fixada e atualizações desligadas

A versão instalada é **fixada** em `config/version.psd1`, hoje a `1.5.5` (última estável em
2026-12-12). Sem pin, duas máquinas montadas com este repo em semanas diferentes acabam em
versões diferentes — o oposto de *clonou, pediu, funciona*.

O instalador baixa o `.msi` da release do GitHub e **só executa depois de duas conferências**:

1. **SHA-256** contra o hash fixado no `version.psd1`
2. **Assinatura Authenticode**, que precisa estar válida e conter `CN=PURSLANE`

Se qualquer uma falhar, o arquivo é apagado sem ser executado e o script para com erro. Um
pin com hash errado falha alto, em vez de instalar algo inesperado em silêncio. O hash só vale para
a versão do pin: com `-Version` diferente e sem `-Sha256`, resta a assinatura, e o log avisa.

Para subir de versão: escolha uma release **não** marcada como *prerelease* e troque
`Version` e `Sha256`. Isso basta para máquinas novas. **`-Install` não atualiza um RustDesk já
instalado**: ele só avisa que a versão difere do pin, e a verificação acusa `[FALHA]` até você
alinhar. Na máquina que já tem o RustDesk, não é preciso desinstalar: o `.exe` oficial atualiza por
cima e mantém ID, senha e configs. Em PowerShell **como Administrador**:

```powershell
$v   = '1.5.5'   # a mesma do pin
$dir = "$env:ProgramFiles\setup-rustdesk"; New-Item -ItemType Directory $dir -Force | Out-Null
$exe = "$dir\rustdesk-$v-x86_64.exe"
Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/$v/rustdesk-$v-x86_64.exe" -OutFile $exe
Get-AuthenticodeSignature $exe | Format-List Status, SignerCertificate   # Valid e CN=Purslane
Get-FileHash $exe                                                        # igual ao da página da release
(Start-Process $exe '--update' -PassThru).WaitForExit()                  # só depois de conferir os dois
Remove-Item $exe
.\Setup.ps1 -Install -Configure -Test
```

O hash do `version.psd1` é o do `.msi`, não serve para o `.exe`. A atualização reinicia o serviço e
derruba a sessão remota por alguns segundos; faça com outro acesso à mão. Se o RustDesk veio do
`.msi`, a lista de aplicativos do Windows pode continuar mostrando a versão antiga: é só o rótulo.

Você não precisa lembrar de olhar o pin: o CI
consulta a última estável a cada execução e emite um **aviso** apontando para
`config/version.psd1` quando o pin fica para trás. Ele avisa e segue verde — ficar parado na
versão fixada é o comportamento seguro, e um `exit 1` quebraria PRs de quem não encostou no
pin. O limite é que o aviso só aparece quando o CI roda; repositório parado, ninguém vê.

Para fixar **outra versão** só numa máquina, copie `config/version.psd1` para
`version-custom.psd1` e troque `Version` **e** `Sha256` ali. Para escapar do pin pontualmente,
numa máquina ainda sem RustDesk:

```powershell
.\scripts\Install-RustDesk.ps1 -Version X.Y.Z -Sha256 <hash>   # outra versão, hash e assinatura
.\Setup.ps1 -Install -Version X.Y.Z                            # outra versão, só a assinatura
.\Setup.ps1 -Install -Version latest                           # última estável, só a assinatura
```

`latest` resolve pela API do GitHub, que já exclui prerelease — o `nightly` nunca entra.
Como a versão só é conhecida em tempo de execução, não há hash a conferir; a assinatura
continua sendo verificada.

**As atualizações automáticas ficam desligadas**, e são duas chaves em dois arquivos
diferentes:

| Chave | Arquivo | O que desliga |
|---|---|---|
| `allow-auto-update = 'N'` | `RustDesk2.toml` (`Config`) | a atualização automática em si |
| `enable-check-update = 'N'` | `RustDesk_local.toml` (`LocalConfig`) | a checagem por nova versão |

A primeira é o que importa: uma atualização no meio de um acesso remoto derruba a sessão e
mexe no serviço. A segunda evita até a consulta.

Cuidado com o prefixo, porque a semântica **inverte** (é o `option2bool` do RustDesk):
chaves `allow-*` só ligam com `'Y'` — o padrão é desligado; chaves `enable-*` ligam com
qualquer coisa **diferente** de `'N'` — o padrão é ligado, e só o `'N'` explícito desliga.

A verificação confere as duas chaves nos quatro arquivos e compara a versão instalada com
o pin. Divergência vira `[FALHA]`, não silêncio.

### Segurança

`allow-remote-config-modification` vem como `'N'` no default: com `'Y'`, quem conecta
pode alterar a configuração da máquina. Se a sua instalação atual usa `'Y'`, a
verificação vai acusar — é intencional, decida conscientemente.

Vale considerar também, pela UI do RustDesk: senha permanente forte, PIN de bloqueio
das configurações (*unlock_pin*) e 2FA/TOTP. Este repositório não mexe nesses itens.

---

## O que é instalado

```
C:\Program Files\RustDesk\           binário (.msi da release fixada, escopo de máquina)
serviço "rustdesk"                   Automatic + recovery: reiniciar 3× a cada 5s
C:\Program Files\setup-rustdesk\     só Administrador escreve aqui
  rustdesk-watchdog.ps1              watchdog materializado do template
  watchdog.log                       rotaciona em 1 MB, mantém 2000 linhas
  rustdesk-awake.ps1                 daemon de energia (só em notebook)
  awake.log                          transições do bloqueio de suspensão
Tarefa "RustDeskWatchdog"            SYSTEM, no boot, a cada 10 min, ao acordar e ao conectar na rede
Tarefa "RustDeskAwake"               SYSTEM, só em notebook, sem limite de duração
Firewall "RustDesk Service"          entrada liberada ao rustdesk.exe em todos os perfis (se faltar)

%LOCALAPPDATA%\Programs\Herdr\       binário (instalador oficial do herdr.dev)
%APPDATA%\herdr\config.toml          config aplicada de config/herdr*.psd1
%APPDATA%\herdr\start-herdr-server.ps1   launcher materializado (não editar)
Tarefa "HerdrServer"                 usuário, no logon, sem limite de duração

# só com .\Setup.ps1 -HerdrApp (opcional)
%LOCALAPPDATA%\Programs\herdr-app\   a janela (instalador oficial, releases.herdr.dev)
%LOCALAPPDATA%\Programs\herdr-core\  herdr-core.exe e hc.exe, o runtime dos terminais dela
%USERPROFILE%\.config\herdr-app\settings.json   só a chave "telemetry": false é gravada
```

Duas camadas de proteção, de propósito: as **recovery actions do SCM** cobrem quedas do
serviço em segundos; o **watchdog** cobre o que o SCM não vê — serviço desinstalado,
desabilitado, **sem as próprias recovery actions**, `stop-service = 'Y'` na config do serviço
(que deixa o acesso remoto morto com todos os indicadores verdes), o serviço **sem IPv6**, ou o
firewall **sem regra de entrada** (que manda toda sessão para o relay).

Quatro cuidados, porque as duas tarefas rodam como SYSTEM (o que falta testar está no item 13 do
[BACKLOG](BACKLOG.md)):

- **Scripts e logs ficam em `C:\Program Files\setup-rustdesk`**, onde só Administrador escreve,
  por herança da pasta. Até então ficavam em `C:\ProgramData\RustDesk`, que um usuário comum
  pode criar antes do setup, e depois trocar o script que o SYSTEM executa. Quem já tinha o
  watchdog ou o daemon migra com `.\Setup.ps1 -Watchdog` e `.\Setup.ps1 -Power`, que também
  apagam os scripts antigos.
- **O watchdog só edita a config do serviço**, nunca o `%APPDATA%` do usuário: SYSTEM gravando
  em pasta que o usuário controla é outra porta para escalada. `stop-service = 'Y'` na config do
  usuário é apontado pela verificação; quem corrige é `-Configure`.
- **`stop-service = 'Y'` é corrigido com o serviço parado**, e a config é conferida antes de
  subir o serviço. O serviço lê a opção da memória: trocar só o arquivo, com ele no ar, não
  religava nada. Com sessão remota em curso, a correção espera a próxima passada.
- **O `rustdesk.exe` é procurado em `Program Files` e no caminho registrado no serviço**, nunca
  no PATH, que pode apontar para um binário qualquer.

O caso do IPv6 é uma corrida no boot: o serviço é `AUTO_START` e sobe antes de a rede ficar
pronta. O log mostra o motivo — `Failed to bind IPv6 socket ... (os error 11001)`, que é
`WSAHOST_NOT_FOUND`: o **DNS** ainda não resolve os servidores STUN, e o serviço segue sem
IPv6 até alguém reiniciá-lo. Não é raro: na máquina de referência aconteceu em **11 dos 13**
boots de 16 a 25/09/2026, e o watchdog corrigiu cada um cerca de 44 s depois do boot. Como
**IPv6 não tem NAT**, perder isso custa justamente o caminho que dispensa hole punching.

No cabo, a rede está pronta quando o watchdog roda no boot. **No Wi-Fi, não**: a passada do
boot vê a máquina sem IPv6 global e não age. Por isso a tarefa também dispara quando o Windows
conecta numa rede (`NetworkProfile` 10000, 30 s de atraso) — ver
[Acordar e conectar viraram eventos](#acordar-e-conectar-viraram-eventos).

O reinício é deliberadamente conservador, porque derruba sessão ativa:

- só age se a máquina **tem** IPv6 global naquele momento — numa rede sem IPv6 ele nunca
  dispara, em vez de reiniciar para sempre;
- no máximo **uma vez por época**, marcado em disco (um STUN fora do ar não vira reinício a
  cada 10 min). Época é o último boot **mais** o último retorno de suspensão — só o boot
  viraria uma trava num notebook, que suspende várias vezes por dia sem reiniciar;
- nunca com **sessão remota em curso** (processo `--cm` no ar) — adia para a próxima passada.

Tudo o que ele decide vai para `watchdog.log`, inclusive as recusas.

---

## Notebooks: bateria, tampa fechada e volta do ocioso

Este repositório nasceu numa máquina de referência **desktop**, e isso estava escrito no
próprio código: o comentário que justifica `-DontStopIfGoingOnBatteries` no watchdog dizia
*"em desktop com nobreak"*. Num portátil, os defaults do Windows quebram a premissa central
daqui — *a máquina está sempre alcançável e o trabalho sobrevive* — de três maneiras que não
são óbvias:

1. **Fechar a tampa suspende a máquina.** O acesso remoto morre e nada avisa.
2. **Uma sessão só de Terminal não conta como atividade.** O timer de ociosidade do Windows
   olha teclado e mouse, e um agente rodando via Herdr pelo Terminal do RustDesk não produz
   nenhum dos dois. O RustDesk 1.5.5 já compensa isso sozinho, segurando a máquina acordada
   em qualquer sessão autenticada; o daemon daqui é a segunda camada (ver abaixo).
3. **O watchdog não sabia o que era acordar.** Os gatilhos eram só o boot e a repetição de
   N minutos.

O passo `-Power` trata os três. Ele entra sozinho no `-All` **quando a máquina tem
bateria**; em desktop não roda, e a seção de energia nem aparece na verificação.

```powershell
.\Setup.ps1 -Power          # só a parte de energia. Exige Administrador.
.\Setup.ps1 -All -Password (Read-Host -AsSecureString 'senha')
```

### O que muda

Os valores ficam em `config/power.psd1` (copie para `power-custom.psd1` para alterar).

| Opção | Padrão | Por quê |
|---|---|---|
| Ação ao fechar a tampa | **nada**, na tomada e na bateria | É a decisão central: tampa fechada é máquina acessível com o painel apagado. |
| Suspender por ociosidade (tomada) | nunca | Na tomada não há o que economizar. |
| Suspender por ociosidade (bateria) | 30 min | Continua existindo **de propósito** — ver abaixo. |
| Hibernar por ociosidade | nunca | Hibernar derruba o serviço e a sessão do Herdr; é o pior caso. |
| Desligar o painel | 10 min / 3 min | Economia gratuita: a captura de tela do RustDesk continua funcionando com o monitor apagado, e em notebook o painel é o maior consumidor isolado. |
| Conectividade de rede em espera | ligada | Só existe em máquina com Modern Standby (S0ix); onde não existe, o passo é pulado sem erro. |
| Power saving do adaptador de rede | **só conferido**, com aviso | *Permitir que o computador desligue este dispositivo* é o suspeito número um de "acordou, mas o RustDesk só reconectou minutos depois". Nenhum cmdlet controla esse bit: o `Disable-NetAdapterPowerManagement` usado até 2026-09 não o mudava num notebook real, desligava o Wake on Magic Packet por tabela e **reiniciava o Wi-Fi a cada `-All`**, o que derruba uma sessão remota feita por ele. O passo agora só avisa, e o ajuste fica manual no Gerenciador de Dispositivos. |
| Economia de energia do adaptador sem fio | desempenho máximo, na tomada e na bateria | O Equilibrado vem com economia **média na bateria**: a placa dorme entre pacotes, e no Terminal remoto isso vira pico de latência e, em sinal fraco, queda. Em máquina com Modern Standby o Windows costuma ocultar a opção e deixar com o driver; aí o passo é pulado sem erro. |

### A suspensão na bateria não é desligada — ela é bloqueada só quando importa

Simplesmente nunca dormir custaria bateria em todas as horas em que ninguém está conectado,
em troca de nada. Quem resolve é um daemon dedicado, a tarefa **`RustDeskAwake`**: a cada 30
segundos ele pergunta se há sessão remota em curso (o processo `--cm`, o mesmo sinal que o
watchdog já usava) e, se houver, chama `SetThreadExecutionState` com `ES_SYSTEM_REQUIRED`.
Ao desconectar, solta.

**O RustDesk faz o mesmo por conta própria.** Na 1.5.5, com qualquer sessão autenticada,
inclusive só de Terminal, ele também pede `ES_SYSTEM_REQUIRED`, e `ES_DISPLAY_REQUIRED` se for
de área de trabalho. A opção é `keep-awake-during-incoming-sessions`, ligada por padrão (só `N`
desliga). O daemon continua como segunda camada, para quando ela estiver em `N`. Isso foi
**lido no código, não observado** num notebook.

Três detalhes que decidem se o daemon funciona:

- **`ES_DISPLAY_REQUIRED` fica de fora.** Segura o sistema acordado e deixa o painel apagar.
- **O estado é por *thread*, não por processo.** A chamada tem que sair da mesma thread que
  continua viva; um `Start-Job` perderia o bloqueio sem erro nenhum.
- **Abaixo de 15% de bateria o daemon solta o bloqueio dele**, mesmo com sessão ativa, porque
  desligar por carga zero no meio de um agente é pior do que suspender. **Isso não solta o do
  RustDesk**: com a opção acima no padrão, a máquina segue acordada até a sessão fechar. Para o
  limiar valer de fato, acrescente `'keep-awake-during-incoming-sessions' = 'N'` ao seu
  `config/custom.psd1` (cópia do `default.psd1`); aí só o daemon segura.

Sair sempre solta: há um `finally` e um handler de `PowerShell.Exiting`. Um daemon morto
deixando a máquina insone para sempre seria pior do que não ter daemon. Quando o processo é
morto sem passar por nenhum dos dois (`Stop-ScheduledTask`, que é como a reinstalação o
reinicia), quem solta é o Windows: o bloqueio some do `powercfg /requests` junto com a thread
— conferido num notebook real.

Reinstalar (`-Power`) **reinicia** o daemon: a instância viva é parada antes de o script e a
tarefa serem trocados, e o `awake.log` ganha um novo `Daemon iniciado`. Sem isso o processo
antigo seguiria rodando o código antigo — ver *Armadilhas conhecidas*.

### Acordar e conectar viraram eventos

O watchdog tem dois gatilhos por evento, além do boot e da repetição de 10 min:

| Evento | Atraso | Sem ele |
|---|---|---|
| `Microsoft-Windows-Power-Troubleshooter` ID 1 (acordou de S3/S4) e `Microsoft-Windows-Kernel-Power` ID 507 (saiu da espera moderna) | 20 s, para o Wi-Fi reassociar | a máquina podia passar um intervalo inteiro depois de acordar com o serviço em estado ruim. Sem o 507, num notebook com Modern Standby o trigger **nunca disparava**: ali o ciclo real é S0 ⇄ espera moderna, e o ID 1 quase não aparece |
| `Microsoft-Windows-NetworkProfile` ID 10000 (conectou numa rede) | 30 s, para o DNS e o Router Advertisement assentarem | no Wi-Fi, o serviço que subiu com o DNS fora do ar ficaria até 10 min sem IPv6 — a passada do boot roda antes de o Wi-Fi associar e não vê IPv6 para corrigir |

O mesmo vale para o carimbo de época abaixo: o "último resume" é o **mais recente** entre
`Kernel-Power 107`, `Power-Troubleshooter 1` e `Kernel-Power 507`. Tarefas registradas antes
do 507 precisam ser reinstaladas (`-Watchdog` e `-Power`) para ganhar o trigger novo; a
verificação avisa enquanto isso não acontece.

O de rede também cobre **trocar de rede sem suspender** (sair de casa para o hotspot do
celular). Ele dispara várias vezes por boot — o Windows registra `Identificando...` e os
adaptadores virtuais do Hyper-V/WSL como conexões — e isso é deliberado: o campo que
distinguiria "conectou com internet" não tem semântica documentada, e filtrar errado perderia
justamente a conexão do Wi-Fi. A rajada é contida pelo `IgnoreNew` da tarefa, e cada passada
custa cerca de 1 s.

Junto veio uma correção que **não é opcional**. A guarda do reparo de IPv6 era "no máximo uma
vez por boot", carimbada com `LastBootUpTime`. Num portátil, que suspende várias vezes por dia
sem reiniciar, uma recusa gravada de manhã valeria até o próximo boot — a proteção virava
trava. O carimbo passou a ser **boot + último resume**:

```
2026-08-20 09:14:02 | Ultimo retorno de suspensao: 2026-08-20 09:13:38 (ha 0 min).
2026-08-20 09:14:03 | Servico subiu sem IPv6 (corrida no boot) e a maquina tem IPv6 global. Reiniciando.
2026-08-20 09:14:16 | IPv6 recuperado apos o reinicio.
```

Com **Fast Startup** ligado o problema é ainda maior: desligar e ligar não é um boot — a
sessão do kernel é hibernada e restaurada, e o `LastBootUpTime` não avança. Este repositório
**não altera** o Fast Startup; a verificação apenas avisa quando ele está ligado.

### O que sobrevive a quê, agora

| Acontece | Máquina | Sessão remota | Trabalho no Herdr |
|---|---|---|---|
| `Win+L` (bloqueia a tela) | acordada | **continua** | continua |
| Fecha a tampa | **acordada** (painel apaga) | continua | continua |
| Ocioso na tomada | acordada | continua | continua |
| Ocioso na bateria, **com** sessão | **acordada** (RustDesk e daemon seguram) | continua | continua |
| Ocioso na bateria, **sem** sessão | suspende em 30 min | — | preservado, retoma ao acordar |
| Bateria abaixo de 15%, com sessão | **acordada**: o daemon solta, o RustDesk não | continua | continua, até a carga acabar |
| O mesmo, com `keep-awake-during-incoming-sessions = 'N'` | suspende por ociosidade | cai | preservado, retoma ao acordar |
| Hibernação ou logoff | — | cai | **morre junto** |

### Diagnóstico

Quando algo não volta direito depois do ocioso, o coletor reúne num arquivo só o que
normalmente se busca em cinco lugares — estados suportados (`powercfg /a`), valores do plano
ativo, quem está segurando a máquina acordada, motivo do último wake, energia do adaptador,
Fast Startup — e **correlaciona** cada evento de retorno com o `watchdog.log` e com o log do
serviço na mesma janela de tempo.

Quando há Wi-Fi, o relatório traz também sinal, banda, canal e taxa (`netsh wlan show
interfaces`), as propriedades avançadas do driver — com `>>` nas que afetam estabilidade:
agressividade de roaming, banda preferida, economia de energia MIMO — e cada conexão e queda
do Wi-Fi na janela, com o motivo (`WLAN-AutoConfig` 8001/8003). É só relatório: os nomes
dessas propriedades mudam por fabricante e são traduzidos, então ajustá-las é decisão
manual, uma por vez, medindo antes e depois. O arquivo contém o SSID e o BSSID; ele vai para a
pasta `diagnostics\` do repositório, que o git ignora, e não deve ser versionado.

Há também uma seção de **rede**, em qualquer máquina: as regras de firewall que citam o
`rustdesk.exe`, cada esgotamento de portas efêmeras (`Tcpip` 4266/4231) na janela, os
processos com mais sockets naquele momento, e cada queda de rede (`NetworkProfile` 10001)
junto das falhas de DNS (`DNS-Client` 1014) — ver
[Fluidez durante a sessão](#fluidez-durante-a-sessão-o-que-depende-de-quem-e-do-quê).

```powershell
.\scripts\Get-PowerDiagnostics.ps1        # somente leitura; eleve para incluir o log do serviço
```

Para uma checagem rápida da rede, sem ler relatório, há uma página com o botão **Verificar
rede**:

```powershell
.\scripts\Show-NetworkCheck.ps1           # abre no navegador; -Json roda uma vez e imprime
```

Ela mostra, numa caixa na própria página: adaptador e sinal do Wi-Fi, IP/gateway/DNS, ping no
roteador e na internet (latência, perda, jitter), DNS e conexão TCP ao servidor do RustDesk,
serviço, firewall, tráfego e portas efêmeras em uso agora, e o histórico de esgotamento de
portas, quedas de rede e timeouts de DNS. O botão **Copiar resultado** dá o texto para colar
numa conversa.

A página é o `scripts\network-check.html`. Aberta direto com dois cliques ela só avisa que
precisa do script: um HTML sozinho não consegue pingar nem ler o firewall — o navegador não
deixa. Por isso o script sobe um servidor mínimo **só em `127.0.0.1`**, numa porta aleatória, e a página chama
o script. O endereço leva um token aleatório e o servidor confere o `Host`: outra página
aberta no navegador não dispara a análise nem lê o resultado. Não altera nada, não precisa de
Administrador, e encerra pelo botão **Encerrar**, por Ctrl+C ou após 15 minutos sem uso.

### O que não está coberto

A máquina de referência é um desktop, e o passo de energia sai limpo nela sem fazer nada. O
que o cobre no dia a dia é `tests/Power.Harness.ps1`, que executa os scripts de verdade contra
um `powercfg`, um Agendador e cmdlets de rede substituídos por stubs, numa cópia temporária do
repositório — o daemon inclusive roda, com a máquina de estados inteira encenada. Isso já pagou
por si, achando dois defeitos que o parser aprovava: um cast que **matava o daemon na partida,
em qualquer máquina**, e o adaptador de rede sendo reescrito a cada execução.

Mas stub não é sistema, e a primeira conferência num **notebook S3 real** (2026-11-12) achou
cinco defeitos que o harness aprovava — entre eles a reinstalação que não reiniciava o daemon
e um notebook S3 tomado por Modern Standby. O que essa rodada **provou** na máquina: o
`powercfg` real grava e a releitura confere; o daemon registra um bloqueio de verdade em
`powercfg /requests` e o solta ao fim da sessão, abaixo do limiar e quando o processo morre; o
trigger de resume dispara depois de uma suspensão S3; o carimbo de época avança ao acordar.

O que **segue sem prova**, porque exige tampa fechada, suspensão ou bateria descarregando:

- fechar a tampa e continuar alcançável;
- o Windows de fato **não suspender** na bateria durante uma sessão só de Terminal;
- o limiar de 15% com a bateria caindo de verdade, e o bloqueio do próprio RustDesk nessa hora;
- o trigger de rede disparando numa troca de Wi-Fi — a consulta dele casa com os eventos
  reais, mas ele nunca foi visto disparando, e o histórico do notebook não ajuda;
- o `Kernel-Power 507` e a conectividade em espera, que só existem em Modern Standby.

A lista completa, com a evidência de cada item validado e o passo a passo de cada pendente,
está no item 0 do [BACKLOG](BACKLOG.md).

Também não está coberto: se, em Modern Standby, a máquina realmente atende conexão nova
enquanto está em espera. Ligar a conectividade em espera torna isso *possível*; não prova que
acontece.

---

## Tela bloqueada não é o mesmo que logoff

Esta é a distinção mais fácil de errar do repositório, e ela decide se o Terminal funciona.

| Estado da máquina | Área de trabalho | Terminal do RustDesk |
|---|---|---|
| **Tela bloqueada** (`Win+L`) | funciona | **funciona** |
| **Logoff / ninguém logado** | funciona (tela de logon) | **recusa** |

Com `Win+L` a sessão do usuário continua existindo (`SessionId 1`), apenas bloqueada — o
Terminal se anexa a ela normalmente. Com **logoff** a sessão deixa de existir, e o Terminal
não tem a que se anexar. O erro é explícito:

```
Erro de login
No active console user logged on, please connect and logon first.
```

Isso **não é defeito de configuração**: nenhuma opção deste repositório, do RustDesk ou do
Herdr faz o Terminal funcionar sem sessão. O caminho é conectar pela **área de trabalho
remota**, que aceita a senha permanente na tela de logon, fazer logon no Windows e só então
usar o Terminal.

Consequência prática para o Herdr: como a tarefa `HerdrServer` dispara **no logon**, uma
máquina recém-iniciada e sem ninguém logado não tem servidor Herdr no ar — e nem teria como
alcançá-lo pelo Terminal. Faça o logon primeiro; o servidor sobe junto.

**Verificado em 2026-08-06** (Windows 11 Pro 26200, RustDesk 1.4.9, cliente Android): após
`shutdown /l`, a conexão de vídeo subiu normalmente e o Terminal recusou com a mensagem
acima. Depois do logon, ambos funcionaram.

---

## O que o Terminal consegue fazer com a tela bloqueada

Com a tela bloqueada você perde **os olhos e as mãos** da máquina, não o resto. O
processo do Terminal continua na sessão interativa do usuário (`SessionId 1`) e a sessão
não é derrubada — mas o desktop de entrada passa a ser inacessível.

| Funciona | Não funciona |
|---|---|
| Shell, arquivos, scripts, rede | Captura de tela (`CopyFromScreen` → *Identificador inválido*) |
| `git`, `gh`, chamadas de API | Teclado (`SendKeys` → **Acesso negado**) |
| Iniciar e parar serviços | Apps da Microsoft Store (Notepad, Calc) |
| Docker: subir o Docker Desktop e rodar containers | Automação de GUI em geral |
| Ollama: subir o serviço e inferir na GPU | |
| Registrar e remover tarefas agendadas | |
| Apps Win32 clássicos — iniciam e criam janela (invisível) | |

Duas pegadinhas:

- **Apps da Store falham com uma mensagem enganosa**: *"o sistema não pode encontrar
  todas as informações necessárias"*. Não é caminho errado — é o desktop indisponível. O
  mesmo comando funciona com a tela desbloqueada. Executáveis Win32 clássicos
  (`charmap.exe`, por exemplo) iniciam normalmente e até recebem um `MainWindowHandle`
  válido; a janela simplesmente não é exibida.
- **`SetCursorPos` retorna `True` e a coordenada realmente muda**, mas não há desktop de
  entrada onde isso produza efeito. É um falso positivo — não use como prova de que a
  automação de mouse está funcionando.

Na prática: quase toda tarefa de engenharia (build, deploy, dados, containers, LLM local)
roda igual com a tela bloqueada. O que não roda é **validar o resultado visualmente**.

### Não consigo rolar a tela nem subir o histórico — é o RustDesk?

Quase sempre **não**. O RustDesk transporta a imagem e repassa os eventos de mouse; ele
não decide o que rola. O culpado costuma estar na pilha de terminais do outro lado.

O caso concreto que motivou esta nota: um agente de IA rodando dentro de um multiplexador
(Herdr), que por sua vez roda dentro do Windows Terminal — três camadas disputando o mesmo
evento de roda:

```
WindowsTerminal.exe -> pwsh -> herdr (client) -> herdr server -> powershell -> agente
```

A causa é o **alternate screen**. Aplicações de tela cheia (vim, htop, TUIs de agentes)
desenham na tela alternativa: não geram scrollback e recebem os eventos de roda
diretamente. Não é que a rolagem falhe — não existe histórico para rolar.

Como confirmar em vez de adivinhar (exemplo com Herdr, mas todo multiplexador tem
equivalente):

```powershell
herdr api snapshot | jq '.. | objects | select(.scroll != null) | .scroll'
# {"max_offset_from_bottom": 0, "offset_from_bottom": 0, "viewport_rows": 42}
```

`max_offset_from_bottom: 0` prova que o buffer está vazio — o problema não está no
transporte, e mexer na configuração do RustDesk não vai resolver.

Saídas, na ordem em que valem a pena:

| Ação | Efeito |
|---|---|
| `pwsh -File .\scripts\Show-AgentTranscript.ps1` | Abre o histórico do chat num pager navegável por teclado — **a única rota que funciona para o chat do agente** |
| `[advanced] scrollback_limit_bytes` | Aumenta o histórico — **só para panes criados depois**; os existentes mantêm o buffer atual |
| `[ui] mouse_capture = false` | Devolve a roda ao terminal em vez de o multiplexador capturá-la |
| `prefix` + `e` (`edit_scrollback`) | Abre o scrollback do pane num editor — serve para shells, **não** para o chat |
| `prefix` + `[` (modo cópia) | Navega e seleciona no próprio pane por teclado — mesmo limite: shells, **não** o chat |

#### Por que o modo cópia não resolve o chat do agente

Vale separar dois sintomas que parecem o mesmo:

- **Shell comum sem rolagem** → é scrollback de verdade. `mouse_capture`, `scrollback_limit_bytes`
  e `prefix` + `e` resolvem.
- **Chat do agente sem rolagem** → não existe buffer para copiar. A TUI ocupa a tela
  alternativa e o Herdr só retém o buffer primário. Verificável:

```powershell
herdr pane read <pane_id> --source recent --lines 20
# devolve apenas o prompt do shell ("❯") — o chat inteiro está fora do buffer
```

Nenhum modo cópia, nenhum aumento de `scrollback_limit_bytes` e nenhuma configuração do
RustDesk recupera esse conteúdo, porque ele nunca chegou ao terminal. O histórico real
vive no `.jsonl` da sessão, e é isso que o `Show-AgentTranscript.ps1` lê.

Duas pegadinhas de ambiente ao rodar o script:

- **Use `pwsh` (PowerShell 7), não o 5.1.** No 5.1 a `ExecutionPolicy` de `LocalMachine`
  costuma estar `Undefined` — equivale a `Restricted` e bloqueia o script com
  `UnauthorizedAccess`. Alternativa: `powershell -ExecutionPolicy Bypass -File ...`.
- **O `less` do Git não está no PATH do PowerShell**, só no Git Bash. O script procura
  nos caminhos de instalação do Git; sem isso, o fallback seria o `more.com`, que não
  rola para trás nem exibe acentos — ou seja, não resolveria nada.

Duas correções em relação a versões anteriores desta nota: o Herdr **tem** modo cópia em
`prefix` + `[`, desde a 0.6.5, e **não há** bypass com `Shift` — o
`right_click_passthrough_modifier` documenta que Shift é intencionalmente não suportado,
porque terminais costumam reservá-lo.

#### Quando o RustDesk *está* na equação: o Terminal embutido

A ressalva acima vale para a **área de trabalho remota**. Ela não vale para o **Terminal
do RustDesk** (o recurso `enable-terminal`), e foi aí que este repositório errou.

O Terminal do RustDesk não é o Windows Terminal transportado: é um widget `xterm.dart`
dentro do cliente Flutter, com um *ring buffer* de ~1 MB de output por sessão — buffer de
saída, não scrollback de terminal. Com um multiplexador ocupando a tela inteira, não há
conteúdo nesse buffer e a roda não tem o que rolar. Nenhuma configuração do host
(`mouse_capture`, `scrollback_limit_bytes`) ou do serviço RustDesk alcança isso: a decisão
é do cliente.

O teste que separa os dois casos:

| Onde você roda | Rola? | Conclusão |
|---|---|---|
| Sentado na máquina | sim | o terminal e o multiplexador estão bem |
| Área de trabalho remota via RustDesk | sim | transporte ok |
| **Terminal do RustDesk** | **não** | limitação do widget de terminal do cliente |

Saídas, quando é este o caso:

- **`Show-AgentTranscript.ps1`** — lê o histórico do `.jsonl` e pagina no `less`. Independe
  do transporte, funciona inclusive pelo cliente Android.
- **Área de trabalho remota** em vez do Terminal — mais pesada, mas a roda funciona.
- **`herdr --remote <ssh-target>`** — o cliente Herdr roda no *seu* terminal local e fala
  com o servidor por SSH. Exige um servidor SSH no host (OpenSSH Server, requer
  Administrador e abre porta — decisão consciente).

Antes de culpar o acesso remoto, reproduza sentado na máquina. Se o comportamento é o
mesmo, o RustDesk está fora da equação — mas se só falha pelo Terminal embutido, ele é
exatamente a causa.

---

## O terminal dentro da sessão (Herdr)

O RustDesk resolve o transporte; ele não resolve o que acontece com o seu trabalho quando
a conexão cai. Por isso o terminal usado dentro da sessão é o [Herdr](https://herdr.dev),
um gerenciador de workspaces que mantém os processos vivos num servidor próprio:

```
WindowsTerminal.exe -> pwsh -> herdr (client) -> herdr server -> shell -> processo
```

O cliente é descartável. Se a conexão RustDesk cair, se a tela bloquear ou se você fechar
o terminal, o `herdr server` continua rodando na sessão do usuário e os processos seguem
com ele — ao reconectar, é só reatachar e o trabalho está no ponto em que parou. É o
mesmo motivo pelo qual se usa `tmux` sobre SSH, com a diferença de que aqui isso vale
também para a conexão gráfica.

Combinado com a configuração da tela bloqueada deste repositório, o resultado é: a máquina
aceita a conexão com a **tela bloqueada**, e o que estava rodando continua rodando.

Note o limite, que é preciso: *tela bloqueada*, não *sem ninguém logado*. Veja
[Tela bloqueada não é o mesmo que logoff](#tela-bloqueada-não-é-o-mesmo-que-logoff).

### O que sobrevive a quê

A pergunta que decide se você pode confiar um trabalho longo a esta stack. A regra é uma
só: **o trabalho continua enquanto o `herdr server` estiver vivo**, e ele vive na sessão do
Windows do usuário.

| Acontece | Servidor | Seu trabalho |
|---|---|---|
| A conexão RustDesk cai | vive | **continua rodando** |
| Você fecha o cliente Herdr ou o terminal | vive | **continua rodando** |
| Você bloqueia a tela (`Win+L`) | vive | **continua rodando** |
| Você fecha a tampa do notebook | vive | **continua rodando**\* |
| A máquina suspende por ociosidade | vive | **continua rodando**\* |
| Você desanexa (`prefix` + `q`) | vive | **continua rodando** |
| **Logoff** | morre | **morre junto** |
| **Reboot / shutdown** | morre | **morre junto** |
| `herdr server stop` | morre | **morre junto** |

\* com o passo de energia aplicado. Fechar a tampa não suspende mais, e a suspensão por
ociosidade fica bloqueada enquanto há sessão remota — ver
[Notebooks: bateria, tampa fechada e volta do ocioso](#notebooks-bateria-tampa-fechada-e-volta-do-ocioso).
Suspender **não** mata o servidor: ele volta com a máquina. Quem mata é logoff ou reboot.

Na primeira metade da tabela você reconecta e o build que estava a 40% está a 70%. É o caso
de uso que justifica o Herdr aqui, e cobre tudo que é falha de rede ou de cliente — o
comum quando se acessa de fora.

#### Quando a rede oscila: mantenha o Terminal do RustDesk vivo

O Herdr preserva o **trabalho**; o **Terminal do RustDesk** é outra camada. Por padrão, quando
a conexão cai, o RustDesk encerra no host o shell daquele Terminal (no código, o serviço de
terminal não persistente é removido quando a conexão termina). O `herdr server` sobrevive,
mas ao reconectar você abre um Terminal novo e reatacha na mão.

Com Wi-Fi instável — de qualquer um dos lados — isso vira rotina. A opção que resolve fica
**no aparelho que conecta**, não no host, por isso este repositório não a aplica:

| Onde | Caminho (interface em pt-BR) | Alcance |
|---|---|---|
| Desktop | **Configurações → Exibição → Outras Opções Padrão → Manter sessões de terminal ao desconectar** | padrão para todos os peers |
| Android | **Configurações → Configurações de exibição → Outras Opções Padrão →** mesma opção | padrão para todos os peers |
| Desktop, só um peer | menu da aba do Terminal → **Manter sessões de terminal ao desconectar** | aquele peer |

A chave interna é `terminal-persistent`. Com ela ligada, o shell continua vivo no host depois
da queda, e a reconexão volta nele. Um Terminal persistente que ficou sem nenhuma aba aberta é
limpo depois de 2 h ociosas. Os nomes e o comportamento foram conferidos no código do
RustDesk 1.4.9, e a chave e o prazo de 2 h de novo no da 1.5.5; a reconexão com a opção ligada
ainda não foi exercitada nesta stack.

O que **não** ajuda aqui é `force-always-relay` (*Sempre conectar via relay*): ele só pula a
espera do punch na hora de conectar, e troca um P2P que funciona por um relay mais distante.
Ver [Conexão direta](#conexão-direta-o-que-dá-para-fazer-contra-a-demora-de-10-s).

#### O que `resume_agents_on_restore` e `pane_history` realmente fazem

Eles atuam na segunda metade da tabela, e é fácil esperar demais deles:

- **Retomam a sessão do agente e a tela do pane.** Na prática o agente é reaberto com
  `--resume`, então a conversa volta e você pode escrever de novo.
- **Não ressuscitam processo nenhum.** Um `npm run build` interrompido pelo logoff não
  recomeça sozinho; um agente que estava trabalhando volta parado, não trabalhando.

Restaurar o histórico não é o mesmo que retomar a execução — a distinção só aparece quando
você precisa dela, geralmente no pior momento.

**Verificado em 2026-08-06**: após um logoff com três sessões de agente abertas, as três
voltaram pelo `--resume`, disponíveis para escrever. Nenhuma retomou trabalho em andamento.

**Consequência prática:** para atravessar um reboot ou logoff, o trabalho precisa ser
retomável por conta própria — script idempotente, job com checkpoint, fila que reprocessa.
Estar dentro do Herdr não basta. Contra queda de conexão, basta e sobra.

### Instalação e autostart

`.\Setup.ps1 -Herdr` (incluído no `-All`) faz os três passos: instala o Herdr se faltar,
aplica a configuração e registra o servidor para subir no logon.

**A instalação usa o instalador oficial** (`https://herdr.dev/install.ps1`), não o winget.
O winget tem um pacote `herdr`, mas é `khanhtd36.herdr-khanhtd36` — um fork de terceiro que
se declara *"Unofficial fork… Not affiliated with or endorsed by the original project"*.
Binário de terceiro numa máquina configurada para acesso remoto irrestrito é uma decisão
que este repositório não toma por você.

#### O que isso significa em confiança

Instalar assim é **download-and-execute**: o que `herdr.dev` servir, roda. Vale saber
exatamente o que protege e o que não protege:

- O `install.ps1` **não é assinado** (Authenticode: `NotSigned`), então não há assinatura a
  validar.
- Ele **exige e confere o SHA-256 do binário** que baixa, com o digest vindo de
  `herdr.dev/latest.json`. O binário final não é aceito sem checksum.
- Logo, a confiança se concentra em **TLS + o domínio herdr.dev**.

O script baixa para um arquivo temporário, registra o SHA-256 do que baixou e só então
executa — em vez de `irm | iex`, que não deixa rastro do que rodou. O hash **não vem
pinado** de propósito: `install.ps1` é um script rolling, e um hash fixo quebraria a
instalação em toda máquina nova a cada release do Herdr. Quem opera uma frota e quer esse
controle usa `-ExpectedSha256 <hash>` e assume atualizar o valor.

**O autostart é uma tarefa agendada `HerdrServer`**, no logon do usuário, `Interactive` /
`Limited`, sem limite de duração (o default de 3 dias mataria o servidor numa máquina que
fica ligada). Ela chama um launcher materializado em
`%APPDATA%\herdr\start-herdr-server.ps1` — fora do repositório de propósito, como o
watchdog: uma tarefa apontando para o clone quebra quando a pasta é movida. O launcher
checa `herdr status server` antes de subir, então disparar a tarefa com um servidor já no
ar não faz nada.

Por que `Interactive` e não SYSTEM: o servidor precisa viver na sessão do usuário
(`SessionId 1`) para os agentes herdarem esse contexto. Na sessão 0 ele não serviria para
nada aqui.

**No `-All` elevado, quem sobe o servidor é essa mesma tarefa**, não um processo filho do
setup, que herdaria a elevação. Desde o Herdr 0.9.4 um servidor elevado
[recusa clientes sem elevação](https://github.com/herdrdev/herdr/blob/v0.9.5/docs/next/website/src/content/docs/windows-beta.mdx):
um terminal comum não conectaria até o próximo logon. Não ligue `allow_unelevated_clients` para
contornar; os panes rodariam como Administrador. (Implementado em 2026-12-22, não testado no
Windows.)

**O launcher resolve o `herdr.exe` a cada logon**, pelos caminhos estáveis que o instalador
mantém (`%LOCALAPPDATA%\Programs\Herdr\bin` e `~\.herdr\packages\standalone\current`), e
só então pelo PATH. Até 2026-11-12 ele carregava o caminho **versionado** de quando foi
gerado: depois de um `herdr update`, todo logon subia o servidor da versão antiga, e o
primeiro cliente novo o derrubava para subir outro — levando o que estivesse rodando. A
verificação acusa as duas pontas: `servidor na mesma versao do binario` e
`launcher do autostart resolve o binario a cada logon`. Quem tem o launcher antigo corrige
com `.\Setup.ps1 -Herdr`, que não reinicia o servidor.

### Herdr app (a janela) — opcional

O [Herdr app](https://github.com/herdrdev/herdr-app) é um produto **separado** do `herdr` de
terminal: outro binário, outro runtime (`herdr-core`, comando `hc`), outro estado. Os
terminais de um não aparecem no outro. Instalar um não substitui nem atrapalha o outro.

```powershell
.\Setup.ps1 -HerdrApp        # ou .\scripts\Install-HerdrApp.ps1 [-WhatIf] [-Update] [-KeepTelemetry]
```

Onde cada um serve nesta stack:

| Você chega por | `herdr` (terminal) | Herdr app + `hc` |
|---|---|---|
| Área de trabalho remota | funciona dentro de um terminal | **janela com rolagem de verdade**, seleção e terminais lado a lado |
| Terminal do RustDesk, tela bloqueada | **abas e panes desenhados no próprio terminal** | sem janela; `hc ls` e `hc attach <t>` alcançam os terminais (`Ctrl+\` solta) |
| Logon | servidor sobe pela tarefa `HerdrServer` | nada no logon: o core sobe na primeira chamada de `hc` ou ao abrir a janela |
| Depois de um reboot | panes voltam conforme a config | terminais mantidos voltam como **shells novos**, não os programas |

Por isso o passo **não entra no `-All`** e não troca o `-Herdr`: o caso central do repo é o
Terminal com a tela bloqueada, e ali o `hc` não desenha nada.

O que o passo faz além do instalador oficial:

- **Confere a assinatura Authenticode** do `herdr-app.exe` e do `herdr-core.exe` (`CN=herdr`)
  e falha se não bater. O instalador oficial só confere SHA-256 contra um manifesto do
  **mesmo** servidor — pega download corrompido, não binário trocado. Limite declarado: o
  instalador do core executa `--version` do binário baixado antes de o passo poder conferir.
- **Desliga a telemetria** (`"telemetry": false` no `settings.json`), que vem ligada de
  fábrica. `-KeepTelemetry` mantém. Um `settings.json` ilegível não é regravado.
- A verificação (`.\Setup.ps1`) ganha a seção *Herdr app* **só quando ele está instalado**,
  e confere as assinaturas a cada rodada.

O que o passo **não** controla: o app se atualiza sozinho, e atualiza o core junto. Não há
opção para desligar — o oposto do pin de versão do RustDesk. É por isso que a assinatura é
conferida a cada verificação, e não só na instalação.

Validado em 2026-11-12 na máquina de referência (app 0.1.15, core 0.1.20): instalação,
assinaturas, `hc run --bg --keep`, `hc ls`/`read`/`send`, e um terminal criado pelo `hc`
sobrevivendo à abertura e ao fechamento da janela, dentro de uma sessão do RustDesk. **Não
validado:** `hc attach` pelo Terminal do RustDesk com a tela bloqueada — ver `BACKLOG.md`.

### Configuração recomendada

As opções vivem em `config/herdr.psd1` e são aplicadas por
`scripts\Set-HerdrConfig.ps1` (não precisa de Administrador). O destino é
`%APPDATA%\herdr\config.toml`. Copie para `herdr-custom.psd1` para personalizar sem sujar
o repositório — ele tem precedência e está no `.gitignore`.

A configuração deste repositório parte de uma premissa concreta: **acesso pelo Terminal
embutido do RustDesk, de outras redes, incluindo Android.** Nesse transporte a roda do
mouse não rola nada, então tudo é orientado a teclado, tela pequena e conexão que cai.

```toml
[ui]
hide_tab_bar_when_single_tab = true   # ganha uma linha
pane_gaps = false                     # ganha linhas e colunas entre panes
sidebar_collapsed_mode = "hidden"     # largura zero ao colapsar (prefix+b reabre)
show_agent_labels_on_pane_borders = true  # sem sidebar, é o que diz quem é quem
mobile_width_threshold = 90           # layout de coluna única no celular
redraw_on_focus_gained = true         # a superfície corrompe mais em sessão remota

[ui.toast]
delivery = "herdr"                    # toast dentro da TUI — atravessa o transporte

[ui.sound]
enabled = false                       # quebrado no Windows até a 0.8.0; falta testar (ver abaixo)

[session]
resume_agents_on_restore = true       # retoma os agentes após restart do servidor

[experimental]
pane_history = true                   # preserva a tela dos panes entre restarts

[advanced]
scrollback_limit_bytes = 10485760     # 10 MB de histórico por pane
```

Sobre `[experimental] pane_history`: é experimental e vem desligado. Ligamos aqui para a tela
dos panes voltar depois de um restart do servidor — se preferir o comportamento oficial, remova
a seção.

> **`pane_history` grava em disco o que aparece nos panes.** O conteúdo vai para
> `session-history.json`, ao lado do `session.json` do Herdr, e pode incluir senhas, tokens e
> prompts exibidos na tela; de lá ele entra em backups. É por isso que o Herdr
> [o deixa desligado](https://github.com/herdrdev/herdr/blob/v0.9.5/docs/next/website/src/content/docs/session-state.mdx).
> Se você costuma ver segredos no terminal, ponha `pane_history = $false` no
> `herdr-custom.psd1`.

Aplique (só a config, sem mexer em instalação nem autostart):

```powershell
pwsh -File .\scripts\Set-HerdrConfig.ps1
```

Ou, editando o `config.toml` na mão, sem reiniciar a sessão:

```powershell
herdr server reload-config
```

O comando responde `"status":"applied"` com `diagnostics` vazio quando o arquivo é válido
— se houver erro de sintaxe, ele aparece ali em vez de derrubar o servidor.

#### Som do Herdr no Windows

`[ui.sound] enabled` está `false` por causa de um defeito do Herdr que **já foi corrigido na
0.8.0** (`#1330` no [CHANGELOG](https://github.com/herdrdev/herdr/blob/v0.9.5/CHANGELOG.md)):
o player de mp3 do Windows esperava eventos do WPF que nunca chegavam num console, estourava
15 s e saía sem tocar nada. Verificamos o defeito na 0.7.2-preview; **a correção ainda não foi
testada nesta stack**, e por isso o padrão continua desligado.

Para testar com a 0.8.0 ou mais nova, ponha `enabled = $true` em `'ui.sound'` no
`herdr-custom.psd1` e aplique. Se não tocar, olhe o `%APPDATA%\herdr\herdr-client.log`: quem toca
é o cliente, e o log do servidor mostra `outcome="ok"` mesmo quando o som falha.

Sem depender do Herdr, a rota que funciona em console é o `SoundPlayer`, que
é síncrono e não depende de dispatcher — chamado por fora do Herdr, por exemplo num hook
`Stop` do Claude Code:

```powershell
[System.Media.SoundPlayer]::new('C:\Windows\Media\Alarm01.wav').PlaySync()
```

Verificado tocando de verdade e chegando pelo loopback do RustDesk. Este repositório não
instala esse hook — fica registrado como opção.

Duas ressalvas que custam tempo:

- **`scrollback_limit_bytes` só vale para panes criados depois.** Os existentes mantêm o
  buffer que já tinham. Abra um pane novo para testar.
- **Grave o `config.toml` como UTF-8 sem BOM**, mesma armadilha do `.toml` do RustDesk
  descrita em [Armadilhas conhecidas](#armadilhas-conhecidas). Faça um backup antes de
  editar: com `config.toml.bak` ao lado, reverter é copiar por cima e recarregar.

### Operando sem a roda do mouse

Pelo Terminal do RustDesk, estes atalhos são o que substitui o mouse. O prefixo é
`ctrl+b` — pressione e solte, depois a tecla da ação.

| Atalho | Ação | Por que importa aqui |
|---|---|---|
| `prefix` + `z` | Zoom no pane (alterna) | O melhor uso de tela pequena: um pane ocupa tudo |
| `prefix` + `b` | Mostra/esconde a sidebar | Recupera colunas quando precisa do conteúdo |
| `prefix` + `e` | Abre o scrollback do pane num editor | Rolagem por teclado em panes de **shell** |
| `prefix` + `[` | Modo cópia: navega e seleciona por teclado | O mesmo, sem sair do pane |
| `prefix` + `h` `j` `k` `l` | Move o foco entre panes | Navegação sem clique |
| `prefix` + `tab` | Alterna para o próximo pane | Ida e volta rápida |
| `prefix` + `c` / `prefix` + `1..9` | Nova aba / vai para a aba N | Com a barra de abas escondida, é como se navega |
| `prefix` + `v` / `prefix` + `-` | Divide vertical / horizontal | |
| `prefix` + `q` | Desanexa (deixa tudo rodando) | Sair sem matar nada |
| `prefix` + `?` | Ajuda com todos os atalhos | |

O `prefix` + `e` **não** serve para o chat do agente — a TUI não gera scrollback. Para ler
o histórico da conversa, use o `Show-AgentTranscript.ps1`.

---

## Estrutura

```
Setup.ps1                       orquestrador
config/default.psd1             opções do RustDesk (copie para custom.psd1)
config/local.psd1               opções do RustDesk_local.toml (copie para local-custom.psd1)
config/version.psd1             versão fixada + SHA-256 do instalador
config/herdr.psd1               opções do Herdr (copie para herdr-custom.psd1)
config/power.psd1               energia em notebook (copie para power-custom.psd1)
lib/RustDeskCommon.psm1         caminhos, elevação, controle do serviço
lib/RustDeskToml.psm1           leitura/escrita do .toml preservando o formato
scripts/Install-RustDesk.ps1    baixa o .msi fixado, verifica, serviço + recovery
scripts/Set-RustDeskConfig.ps1  aplica as opções nas duas configs
scripts/Set-RustDeskPassword.ps1  senha permanente, sem eco e sem histórico
scripts/Install-Watchdog.ps1    watchdog + tarefa agendada (boot, intervalo, resume)
scripts/Set-PowerConfig.ps1     plano de energia e adaptador de rede (só notebook)
scripts/Install-AwakeGuard.ps1  daemon que segura a suspensão durante a sessão
scripts/Get-PowerDiagnostics.ps1  coletor read-only para o retorno do ocioso
scripts/Install-Herdr.ps1       instalador oficial + servidor no logon
scripts/Install-HerdrApp.ps1    opcional: Herdr app + hc, assinatura e telemetria
scripts/Set-HerdrConfig.ps1     aplica as opções no config.toml do Herdr
scripts/Show-AgentTranscript.ps1  lê o histórico do agente num pager
scripts/Show-NetworkCheck.ps1   serve a página "Verificar rede" e roda as checagens
scripts/Enable-PrivacyMode.ps1  liga o privacy mode por padrão (roda em quem controla)
scripts/network-check.html      a página: botão, caixa de resultado, estilo
scripts/Test-RustDeskSetup.ps1  verificação (PASS/FALHA/AVISO, exit 1 se falhar)
scripts/watchdog/               template do watchdog
scripts/awake/                  template do daemon de energia
scripts/linux/setup-herdr.sh    Herdr no Linux: instala, configura e autostart
scripts/macos/setup-macos.sh    macOS: instala, configura, verifica e desfaz
config/macos/                   opções do macOS (copie para <nome>-custom.conf)
docs/                           tutorial, diagnóstico de rede, macOS e Linux
tests/RustDeskToml.Tests.ps1    testes de TOML, pin, WhatIf e regressões, sem instalação real
tests/Test-Syntax.ps1           parser + ASCII em todos os scripts
tests/Power.Harness.ps1         harness de execução, com powercfg stubado
tests/SetupHerdr.Tests.ps1      setup do Herdr no Linux, com systemd falso
tests/macos/                    testes do macOS, com raiz e comandos falsos
.github/workflows/ci.yml        roda todos a cada PR e push na main, mais
                                shellcheck e o aviso de pin desatualizado
```

---

## macOS

`./scripts/macos/setup-macos.sh --all --password` instala e configura RustDesk e Herdr em Macs Intel
e Apple Silicon. A instalação e a conexão remota já foram feitas de verdade num Mac Intel; veja o que
ainda não está provado, os limites e como desfazer em [`docs/macos.md`](docs/macos.md).

---

## Linux

Este repositório é validado no Windows. Há **suporte inicial** para Linux em
[`docs/linux.md`](docs/linux.md): o Herdr (instalação, config e autostart por systemd user
unit) está automatizado em `scripts/linux/setup-herdr.sh` e foi executado em Ubuntu 26.04;
o RustDesk está documentado passo a passo, mas ainda é manual.

A armadilha equivalente à "tela bloqueada" lá é outra: **com Wayland, a tela de logon só é
acessível pela captura DRM** (RustDesk 1.5.4+, desligada por padrão). Sem ela, exige X11, que
GNOME 50 e KDE Plasma 6.8 não oferecem mais.

---

## Requisitos

- Windows 10/11 (para macOS e Linux, veja as seções acima)
- Windows PowerShell 5.1 (já vem no Windows) ou PowerShell 7+
- Privilégios de Administrador para instalar e configurar o RustDesk (o passo do Herdr não
  eleva)
- Acesso à internet para os dois instaladores (`github.com` para o `.msi` do RustDesk,
  `herdr.dev` para o Herdr, `releases.herdr.dev` para o Herdr app opcional). Sem ele, use `-SkipInstall` / `-SkipHerdrInstall` sobre
  instalações existentes.
- **`winget` não é mais necessário.** O pacote `RustDesk.RustDesk` foi retirado do
  repositório winget, então a instalação baixa o `.msi` direto da release — o que também é
  o que torna o pin de versão possível

---

## Armadilhas conhecidas

Coisas que custaram tempo para descobrir e estão codificadas aqui:

- **Parar e iniciar o serviço pela interface do RustDesk recria o serviço do zero.** *Parar
  serviço* faz `sc delete`; *Iniciar serviço* faz `sc create` — um serviço novo, **sem as
  recovery actions** que o `-Install` aplicou. O `--install-service` que o watchdog usa para
  reinstalar cai no mesmo caminho. Sem recovery, uma queda do serviço espera a próxima passada
  do watchdog (até 10 min) em vez de 5 s. O watchdog agora reaplica. E ao religar, o RustDesk
  grava `stop-service = ''`, que **remove** a chave: ausente é o estado canônico de "ligado",
  e a verificação aceita. **Encontrado em 2026-09-25**, na máquina de referência, cinco dias
  depois de o serviço ser parado pela interface.

- **`powershell.exe` iniciado de dentro do `pwsh` 7 perde `Expand-Archive`, `Get-FileHash` e
  `Get-AuthenticodeSignature`.** O 5.1 herda o `PSModulePath` do pai, com a pasta de módulos
  do 7 **na frente** da dele, tenta carregar `Microsoft.PowerShell.Archive`/`.Utility`/
  `.Security` na versão do 7 e falha — *"o módulo não pôde ser carregado"*, *"não é
  reconhecido como nome de cmdlet"*, *"sobrecarga para ExtractToDirectory"*. Os instaladores
  de terceiros rodam exatamente assim (um `powershell.exe` filho), e o do Herdr usa
  `Expand-Archive`: com o setup partindo do `pwsh` 7, a instalação morria ali. Agora
  `Start-WindowsPowerShellFile` limpa o `PSModulePath` do filho, e a lib limpa o da própria
  sessão quando ela **é** um 5.1 nessas condições. **Encontrado em 2026-11-12**; há teste de
  regressão que roda os três cmdlets num filho de verdade.
- **O launcher do Herdr não pode carregar caminho de versão.** O instalador do Herdr põe o
  binário em `releases\<versão>\` e mantém junctions estáveis; o PATH do usuário aponta para
  a pasta versionada. Resolver `herdr.exe` **na hora de gerar** o launcher congelava a versão
  no autostart. Ver [Instalação e autostart](#instalação-e-autostart).
- **`[uint32]0x80000000` estoura em PowerShell.** O literal hexadecimal é lido como `Int32`
  (-2147483648) e o cast falha com *Value was either too large or too small for a UInt32*.
  Essa é a constante `ES_CONTINUOUS` do `SetThreadExecutionState` — com ela, o daemon morria
  na partida, em qualquer máquina. O parser não acusa; só executar acusa. Monte a flag com
  `[Convert]::ToUInt32('80000000', 16)`. **Encontrado em 2026-08-20**, rodando o daemon num
  harness com o resto stubado; há teste de regressão.
- **`$array -notmatch 'x'` não significa "nenhum elemento casa".** Em array, `-notmatch`
  devolve os elementos que *não* casam, e uma lista não-vazia é *truthy* — o assert passa
  sempre. Para "nenhum", conte os que casam. Dois testes deste repositório deram falso
  positivo por isso, e um deles escondia um bug real: o adaptador de rede sendo reescrito a
  cada execução.
- **`powercfg /setacvalueindex` não tem efeito sem `powercfg /setactive` depois.** O valor
  entra no esquema e o sistema segue usando o antigo. O script imprime sucesso, a leitura
  de conferência confirma, e a máquina continua suspendendo — a mesma família de falha do
  `-WhatIf` que gravava: convincente e errada.
- **`LastTaskResult = 267009` não é "a tarefa está rodando".** `267009` (`0x41301`,
  `SCHED_S_TASK_RUNNING`) só aparece enquanto o **último pedido de execução** foi o que está
  rodando. A `RustDeskAwake` é `MultipleInstances IgnoreNew`: um `Start-ScheduledTask` com o
  daemon vivo é **recusado** e regrava o campo com `2147946720` (`0x800710E0`) — com a tarefa
  `Running` e o daemon intacto. A verificação exigia `267009` e dava `[AVISO]` permanente.
  Para saber se está de pé, olhe o **estado** (`State -eq 'Running'`). **Encontrado em
  2026-11-12**, no primeiro notebook em que a tarefa foi reinstalada por cima de si mesma.
- **`Register-ScheduledTask -Force` não reinicia nada.** Ele troca a definição e deixa a
  instância viva onde está: o `powershell.exe` antigo segue com o **código antigo em memória**,
  e com `IgnoreNew` o `Start` seguinte é recusado sem erro. Reinstalar o daemon gravava o
  script novo, anunciava sucesso e nada mudava — o PID e o `awake.log` eram os de antes. Para
  trocar o código de uma tarefa de longa duração: `Stop-ScheduledTask`, **esperar** o estado
  sair de `Running`, e só então registrar e iniciar. O watchdog não tem esse problema: cada
  passada é um processo novo, que lê o script do disco.
- **`Unregister-ScheduledTask` não mata a instância em execução.** A tarefa some do Agendador
  e o processo fica órfão até o próximo boot. Pare antes de apagar.
- **O `powercfg /a` lista também os estados que a máquina *não* tem.** Num notebook S3 a saída
  traz `Em Espera (S0 Ocioso com Baixo Consumo de Energia)` no bloco dos **indisponíveis**, com
  o motivo embaixo. Casar `S0` na saída inteira deu Modern Standby numa máquina S3, e a
  conectividade em espera foi gravada onde não existe espera moderna. Os cabeçalhos são
  traduzidos; o que não muda é a forma — o primeiro bloco, até a primeira linha em branco, é o
  dos disponíveis (`Test-ModernStandbyAvailable`).
- **`powercfg /requests` exige Administrador** — sem elevação devolve só a mensagem de erro — e
  lista bloqueios de qualquer origem: um `[DRIVER]` de áudio tocando aparece em `SYSTEM:` do
  mesmo jeito. O do daemon é a linha `[PROCESS] ...\powershell.exe`. `Get-NetAdapterPowerManagement`
  tem a mesma armadilha de elevação: sem ela devolve vazio, que parece "o driver não expõe".
- **Os rótulos do `powercfg` são traduzidos em Windows localizado.** Procurar por
  `Current AC Power Setting Index` dá falso negativo em pt-BR, do mesmo jeito que
  `IsInRole('Administrator')` com string. O que não muda é o formato do valor: os índices
  saem como `0x00000000` e são os únicos campos nesse formato na saída de `/q` de um
  subvalor — as duas últimas ocorrências são AC e DC, nessa ordem.
- **`SetThreadExecutionState` é por *thread*, não por processo.** A chamada tem que sair da
  mesma thread que continua viva. Um `Start-Job` ou runspace novo perde o bloqueio sem erro
  nenhum, e a máquina suspende com a sessão remota aberta.
- **Com Fast Startup ligado, desligar e ligar não avança o `LastBootUpTime`.** A sessão do
  kernel é hibernada e restaurada. Qualquer guarda de "uma vez por boot" carimbada só com o
  boot vira permanente — por isso o watchdog carimba boot **mais** último resume.
- **Gravar o `.toml` com `Set-Content -Encoding UTF8` adiciona BOM.** O formato nativo do
  RustDesk é UTF-8 **sem** BOM com quebras LF. `lib/RustDeskToml.psm1` grava no formato
  certo e remove BOM existente; a verificação acusa se aparecer.
- **`Stop-Process` no processo de sessão 0 não para o serviço.** O SCM entende como falha
  e as recovery actions o religam em 5 segundos — no meio da edição da config. A parada
  precisa passar pelo SCM (`Stop-Service` + `WaitForStatus('Stopped')`).
- **O serviço não recarrega a config sozinha.** Editar o arquivo com ele no ar não tem
  efeito, e ele ainda pode regravar por cima ao sair. Edite com o serviço parado.
- **`$WhatIfPreference` não atravessa fronteira de módulo.** Uma função exportada de
  `lib/*.psm1` roda com o preference do escopo *dela*, não o do script que a chamou. Por
  isso `Set-RustDeskConfig.ps1 -WhatIf` chegou a **gravar de verdade** (e a parar o
  serviço) enquanto imprimia uma simulação convincente na tela. Quem chama `Set-TomlOption`,
  `Set-TomlSectionValue` ou `Set-TomlTopLevelValue` precisa repassar
  `-WhatIf:$WhatIfPreference` explicitamente, e
  efeitos colaterais fora do módulo (parar/subir serviço) precisam de guarda própria. Há
  teste de regressão para as duas coisas.
- **`IsInRole('Administrator')` com string falha em Windows localizado.** Em pt-BR o nome
  do grupo é traduzido e a checagem dá falso negativo. Use o enum `WindowsBuiltInRole`.
- **`Get-ScheduledTask` sem elevação devolve vazio** para tarefas de SYSTEM, em vez de
  negar acesso — um falso negativo silencioso.
- **`Start-Process explorer.exe` com argumentos não lança a UI.** O explorer trata a
  string inteira como caminho a abrir. Para lançar sem elevação a partir de um console
  elevado, use uma tarefa agendada temporária (`Interactive` / `Limited`).
- **Detectar "a tela está bloqueada" é mais difícil do que parece.** Duas técnicas comuns
  mentem no Windows 11 (26200): `quser` reporta a sessão como `Ativo` mesmo bloqueada, e
  `OpenInputDesktop` + `UOI_NAME` devolve `Default` em vez de `Winlogon`. `Get-Process
  LogonUI` acertou nos testes — nenhum script deste repositório depende disso hoje, mas
  fica o registro para quem for escrever uma checagem.
- **Logo após o bloqueio existe uma janela de corrida de alguns segundos.** Cerca de 6s
  depois de `LockWorkStation`, o `LogonUI` já estava no ar e a captura de tela **ainda
  funcionava**, devolvendo a imagem da própria lock screen; só depois o acesso gráfico
  caiu de vez. Quem checar estado imediatamente após o lock lê um resultado inconsistente
  — aguarde a transição terminar.

---

## Limite conhecido

**O autostart do Herdr foi validado em 2026-08-06**, com logoff real. Registrado aqui
porque a evidência é o que dá confiança, não a afirmação:

| | Antes do logoff | Depois do logon |
|---|---|---|
| Logon da sessão | — | 20:00:50 |
| `HerdrServer` disparou | 16:38:46 (manual) | **20:00:50** |
| PID do servidor | 2908 (15:06) | **22912 (20:00:51)** |
| `herdr status server` | — | `running` |

O servidor antigo morreu com o logoff e um novo nasceu **1s após a tarefa disparar**,
antes de qualquer cliente ser aberto.

Para saber se essa tarefa está de pé, olhe o **estado** (`Running`), não o `LastTaskResult`:
`herdr server` roda em foreground, então a tarefa fica ativa enquanto o servidor que ela subiu
vive. O `267009` só aparece enquanto o último pedido de execução é o que está rodando — ver
[Armadilhas conhecidas](#armadilhas-conhecidas).

Nenhuma verificação automatizada cobre o caminho real de ponta a ponta: **conectar de
outra máquina com a tela bloqueada e abrir o Terminal**. As checagens confirmam que a
configuração está correta nos dois perfis, não que a conexão funciona. Faça esse teste
manualmente — `Win+L` e conecte de outro dispositivo.

**Validado manualmente em 2026-08-04** (Windows 11 Pro 26200, RustDesk 1.4.9): com a
sessão já conectada por RustDesk, bloquear a tela via `LockWorkStation` **não derrubou o
Terminal** — a sessão console permaneceu `Ativo`, o serviço `rustdesk` seguiu `Running` e
os comandos continuaram executando sem reconexão. É um único ponto de dado, de uma
máquina configurada por este repositório; repita na sua.

**Revalidado em 2026-08-06**, na mesma máquina, depois de a configuração passar a ser
aplicada por `-All` (as 28 chaves do RustDesk — 14 × 2 perfis — verificadas com elevação,
`allow-remote-config-modification` corrigido para `'N'` nos dois): o teste de tela
bloqueada **voltou a funcionar**. Continua sendo um ponto de dado de uma única máquina.

**Revalidado em 2026-08-07**, depois do merge do backlog e com a verificação elevada em
51 PASS / 0 avisos. O bloqueio foi disparado por `LockWorkStation` a partir da própria
sessão remota (o `Win+L` do cliente não chega à máquina): a conexão **não caiu**, o
Terminal seguiu executando e nada travou. Ao fim, `query session` continuava com o console
`Ativo` e o serviço `Running`.

Vale o registro preciso do que esse ponto de dado cobre: uma sessão **já conectada**
sobrevivendo ao bloqueio. Ele não exercita a conexão *nova* contra a tela de logon — para
isso é preciso desconectar antes de bloquear. O teste de 2026-08-06 cobriu esse outro caminho.

Na mesma data, o **caminho completo** também foi exercitado: desconectar, bloquear a tela
com a máquina sem ninguém conectado, e então **conectar do zero**. A tela de logon apareceu,
a senha permanente autenticou e o Terminal abriu normalmente. A evidência que fecha o ponto
é objetiva — durante a sessão de Terminal, `Get-Process LogonUI` seguia ativo na sessão 1,
ou seja, **a tela continuava bloqueada enquanto os comandos rodavam**. Não houve desbloqueio.

Como bloquear a tela quando não há ninguém na máquina para apertar `Win+L`, e a própria
conexão será encerrada:

```powershell
Start-Sleep -Seconds 45; rundll32.exe user32.dll,LockWorkStation
```

Desconecte durante os 45 segundos. O processo sobrevive à queda da conexão, porque
desconectar **não** encerra a sessão do Windows.

O que este teste **não** cobriu, para não se confundir depois: houve bloqueio e
desbloqueio de tela, não logoff. O processo do servidor Herdr seguiu sendo o mesmo de
antes do teste e a tarefa `HerdrServer` não foi disparada por ele. A prova do autostart é a do
logoff real de 2026-08-06, no começo desta seção.

Se falhar mesmo com tudo verde, olhe os logs:

```powershell
.\Setup.ps1 -Test -ShowLogs      # como Administrador, para incluir os logs do serviço
```

Um sintoma já visto: `Failed to start ipc_cm server at path \\.\pipe\RustDesk\query_cm:
Acesso negado`. Indica um processo `--cm` órfão segurando o named pipe. A verificação
avisa quando encontra mais de um.

Não tente isolar isso com **logoff**: sem sessão de usuário o Terminal recusa a conexão de
saída (ver [Tela bloqueada não é o mesmo que logoff](#tela-bloqueada-não-é-o-mesmo-que-logoff)),
e você troca um sintoma por outro em vez de isolar. Para limpar um `--cm` órfão, feche a
sessão remota, confirme com a verificação que sobrou só um, e reconecte.

---

## Licença

[MIT](LICENSE). Os scripts e a documentação deste repositório são livres para usar,
modificar e redistribuir.

O que este repositório **não** licencia: ele não redistribui binário nenhum. O
`Install-RustDesk.ps1` baixa o `.msi` da release oficial e o Herdr vem do instalador
do projeto dele — cada um sob a licença do seu próprio projeto
([RustDesk](https://github.com/rustdesk/rustdesk), [Herdr](https://herdr.dev)).
