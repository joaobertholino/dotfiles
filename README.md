# Dotfiles — Arch Linux

Configurações pessoais para Arch Linux, com Hyprland/Wayland e KDE Plasma disponíveis na máquina. O repositório reúne a configuração do desktop, do terminal e de aplicativos, além da automação de atualização dos dotfiles.

## Imagem do desktop

![Desktop](https://i.imgur.com/o229UuT.png)

*Espaço reservado para a imagem do desktop.*

## Organização

| Caminho | Conteúdo |
| --- | --- |
| `.bashrc`, `.bash_aliases`, `.bash_profile`, `.profile` | Ambiente e aliases do shell |
| `.config/hypr/` | Configuração Lua do Hyprland, atalhos, monitor, mesa digitalizadora e scripts |
| `.config/waybar/` | Barra de status, estilo e indicadores |
| `.config/kitty/` | Terminal Kitty |
| `.config/alacritty/`, `.config/tmux/` | Configuração do Alacritty e da sessão tmux |
| `.config/fastfetch/` | Resumo do sistema e hardware, sem logo |
| `.config/Thunar/`, `.config/xfce4/` | Preferências e ações do gerenciador de arquivos |
| `.config/systemd/user/` | Unidades de usuário versionadas |
| `.local/bin/auto-push.sh` | Atualização automática dos repositórios |
| `.config/Kvantum/`, `.config/gtk-3.0/`, `.config/gtk-4.0/` | Aparência de aplicativos Qt e GTK |

O repositório principal usa a pasta pessoal como árvore de trabalho. O `.gitignore` seleciona os arquivos a versionar. Configurações locais do KDE Plasma e do qpdfview ficam fora dessa seleção.

## Hyprland e Waybar

A entrada é `.config/hypr/hyprland.lua`. Os módulos em `.config/hypr/modules/` separam aparência, entrada, monitor, atalhos e regras. A configuração atual usa a API Lua do Hyprland.

O monitor configurado é `HDMI-A-1`, em 1920 × 1080 a 120 Hz. O script de orientação alterna entre paisagem e retrato e atualiza os valores de transformação do monitor e da mesa Wacom. Os atalhos são `Ctrl+O` e `Super+Alt+O`.

A Waybar mostra os espaços de trabalho, uso do disco, relógio, estado da área de trabalho, memória, CPU, rede, áudio, microfone e Bluetooth. O relógio abre o Zen-Cal ao clicar.

### Atalhos principais

| Atalho | Ação |
| --- | --- |
| `Super+Enter` | Abrir Alacritty |
| `Super+Espaço` | Abrir Hyprlauncher |
| `Super+Alt+E` | Abrir Emacs |
| `Super+Alt+X` | Abrir Xournal++ |
| `Super+H/J/K/L` | Mover o foco |
| `Super+1…0` | Trocar de espaço de trabalho |
| `Super+Shift+1…0` | Mover janela para outro espaço |
| `Print` | Capturar uma região |
| `Ctrl+O` | Alternar a orientação do monitor e da mesa |

Consulte `.config/hypr/modules/bindings.lua` para a lista completa. As capturas do Hyprland são salvas em `~/Images/screenshots`.

## Terminal e Fastfetch

O Kitty inicia ou reutiliza a sessão tmux `main`. A tecla de prefixo do tmux é `Ctrl+A`. Os arquivos de configuração estão em `.config/kitty/kitty.conf` e `.config/tmux/tmux.conf`.

O comando `fastfetch` exibe sistema, kernel, tempo ligado, CPU, GPU, monitor, memória e discos. O logo está desativado. O arquivo `config-tmux.jsonc` aponta para `config.jsonc` para manter a compatibilidade com sessões Bash que ainda usam a função antiga.

## Submódulos

| Diretório | Projeto |
| --- | --- |
| `.config/prelude-personal` | [Configuração pessoal do Prelude Emacs](https://github.com/joaobertholino/prelude-emacs) |
| `.config/xournalpp` | [Xournal++](https://github.com/joaobertholino/xournalpp) |
| `.config/dunst` | [Dunst](https://github.com/joaobertholino/Dunst) |
| `.config/zen-cal` | [Zen-Cal](https://github.com/joaobertholino/zen-cal) |

Os submódulos usam as URLs de `.gitmodules`. Consulte o README de cada projeto para sua configuração.

## Obter os arquivos

Clone em um diretório separado para revisar os arquivos antes de aplicá-los.

```sh
git clone --recurse-submodules https://github.com/joaobertholino/dotfiles.git "$HOME/src/dotfiles"
```

Faça backup das configurações existentes antes de copiá-las. Revise os caminhos `/home/joaob`, o nome do monitor, a identificação da mesa e as fontes para o seu computador. Os dotfiles não instalam os aplicativos nem reproduzem todas as configurações do sistema.

## Atualização automática

O script `~/.local/bin/auto-push.sh` processa o repositório principal, os submódulos presentes e os repositórios independentes diretamente dentro da pasta pessoal. Os submódulos são enviados antes de suas referências no repositório pai. O script cria commits das alterações selecionadas pelo Git e interrompe o envio afetado quando há conflitos ou divergência com o remoto.

Para conferir os repositórios sem criar commits ou enviar alterações:

```sh
~/.local/bin/auto-push.sh --dry-run
```

O agendamento de usuário executa a cada hora, com atraso aleatório de até dois minutos. Em uma instalação preparada, habilite-o e consulte seu estado com

```sh
systemctl --user daemon-reload
systemctl --user enable --now git-auto-push.timer
systemctl --user list-timers git-auto-push.timer
journalctl --user -u git-auto-push.service -n 50
```

Para executar uma vez, use `systemctl --user start git-auto-push.service`. Isso pode criar commits e enviá-los aos remotos.
