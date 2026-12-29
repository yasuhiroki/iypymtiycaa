[![CircleCI](https://circleci.com/gh/yasuhiroki/iypymtiycaa.svg?style=svg)](https://circleci.com/gh/yasuhiroki/iypymtiycaa)

# iypymtiycaa

This repository is my tips and useful scripts for me.

## Terminal tools/tips

- [WezTerm](https://github.com/wez/wezterm)
- zsh
  - [zimfw](https://github.com/zimfw/zimfw)
  - [zshef](https://github.com/yasuhiroki/zshef)
- [vim](https://github.com/vim/vim)
  - [my vimrc](https://github.com/yasuhiroki/vimrc)
  - [universal-ctags](https://github.com/universal-ctags/ctags)
- [ripgrep](https://github.com/burntsushi/ripgrep)
- [ast-grep](https://github.com/ast-grep/ast-grep)

### Git

- [git](https://github.com/git/git)
- [gh](https://github.com/cli/cli)
- [gitU.vim](https://github.com/yasuhiroki/gitU.vim)
- [betterleaks](https://github.com/betterleaks/betterleaks)

### AI

- skills
  - `npx skills add yasuhiroki/iypymtiycaa/skills`
- plugin
  - `agy plugin install https://github.com/yasuhiroki/agy/wezterm-ai-state`
  - `copilot plugin install yasuhiroki/iypymtiycaa:copilot/wezterm-ai-state`
  - `/plugin install wezterm-ai-state --marketplace yasuhiroki/iypymtiycaa` (Claude Code)

### Docker

- Docker Desktop for Mac

### Formetter / Parser

- JSON
  - [jq](https://github.com/stedolan/jq)
  - [gron](https://github.com/tomnomnom/gron) (Make JSON greppable)
  - [jo](https://github.com/jpmens/jo) (Create JSON from CLI)
    - ```bash
      $ jo a=1 b=2
      {"a":1,"b":2}
      ```
- YAML
  - [yq](https://github.com/kislyuk/yq) (extend jq)
- HTML
  - [pup](https://github.com/ericchiang/pup)

## Development tools/tips

- [asdf](https://github.com/asdf-vm/asdf) (language version manager)
  - ruby
  - nodejs
  - golang

### Documentation

- ruby
  - `ri`: CLI tool to read ruby document

### API Documentation

- [OpenAPI](https://github.com/OAI/OpenAPI-Specification)
  - [Stoplight studio](https://stoplight.io/studio/)
    - 3rd party app to edit openapi yaml
    - [my sample repository](https://github.com/yasuhiroki/stoplight-studio-sample)
  - with ruby
    - [committee](https://github.com/interagent/committee)
    - [Ruby Kaigi 2019] [How to use OpenAPI3 for API developer](https://rubykaigi.org/2019/presentations/ota42y.html)

## Chrome extension

### Vimium

Custom key mappings

```
map <C-d> scrollPageDown
map <C-u> scrollPageUp
```

## My Macbook configuration

### Keyboard

![](./img/mac-pref-keyboard.png)

Off `Search man Page Index in Terminal`, conflict with Android Stduio  
![](img/mac-pref-keyboard-shortcut.png)

On `Use keyboard navigation to move focus between controls`  
![](img/mac-pref-keyboard-navigation.png)

Off `Live Conversion`  
![](img/mac-pref-keyboard-live-conversion.png)

### Tracpad

Swipe with three fingers  
![](img/mac-pref-tracpad.png)

## Android Studio

[./android/README.md](./android/README.md)

---

> If you put your mind to it, you can accomplish anything.
>> Doc. Brown

