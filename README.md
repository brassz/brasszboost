# Brassz Boost

Painel unico de boost para CS2. Aplica no **registro** e instala um helper **oculto no logon**. Depois de clicar **APLICAR BOOST**, pode fechar o painel - nao precisa deixar aberto no jogo.

O Debloat nao e copiado. Dispara o script oficial:

```powershell
& ([scriptblock]::Create((irm "https://debloat.raphi.re/")))
```

Fonte: [Raphire/Win11Debloat](https://github.com/Raphire/Win11Debloat) (MIT).

## Abrir

**Quem usa:** dois cliques em `dist\BrasszBoost.exe` (ou no EXE do ZIP). O Windows pede administrador; aceite. Cole a key e clique ATIVAR.

**Voce (desenvolvimento):** `Launch.bat` como admin, ou o mesmo EXE.

Para gerar o EXE de novo: `Tools\Build-Exe.ps1`  
Para zipar so o EXE: `Tools\Pack-Release.ps1`

## Logo

Troque o arquivo:

`assets/logo.png`

PNG 512x512 (fundo transparente). Depois rode `Tools\Build-Exe.ps1` para atualizar o icone do EXE. Cores oficiais em `assets/brand-colors.txt`.

## Persistencia (sem painel aberto)

| Ajuste | Onde fica |
| --- | --- |
| Prioridade High do CS2 | `IFEO\cs2.exe\PerfOptions` CpuPriorityClass=3 |
| Win32PrioritySeparation=26 | `HKLM\SYSTEM\ControlSet001\Control\PriorityControl` |
| NDU desativado (Start=4) | `HKLM\SYSTEM\ControlSet001\Services\Ndu` |
| GPU dedicada CS2 | `HKLM\SOFTWARE\Microsoft\DirectX\UserGpuPreference` GpuPreference=2; |
| Timer 1ms + reforco CS2 | Tarefa **BrasszBoost Helper** no logon (janela oculta) |

Reinicie o PC uma vez apos o boost completo (NDU, HAGS, Win32Priority).

## Keys de acesso

Quem recebe o ZIP **precisa de uma key**. Sem key o painel nao abre. A key **expira sozinha** na data.

### Voce (emissor)

1. Rode uma vez `Tools\GerarKey.ps1` (cria `Tools\private.xml` nesta maquina).
2. No painel, bloco **Gerar key temporaria**: 1 / 3 / 7 / 15 / 30 / 90 dias.
3. Copie a key e mande no WhatsApp/Discord.
4. Para gerar o EXE e o ZIP: `Tools\Pack-Release.ps1` (sai `dist\BrasszBoost.exe` + `BrasszBoost-dist.zip`).

**Nunca envie** `Tools\private.xml`. Se enviar, a outra pessoa consegue gerar keys.

Guarde um backup de `Tools\private.xml`. Sem ele voce nao emite mais keys deste app.

### Quem recebe

1. Extrai o ZIP e da dois cliques em `BrasszBoost.exe`.
2. Aceita o administrador do Windows.
3. Cola a key e clica **ATIVAR**.

Se o SmartScreen aparecer: Mais informacoes -> Executar mesmo assim.

Quando acabar o prazo, o painel trava e pede outra key. O helper oculto tambem para.

## Restaurar

O botao **Restaurar padrao** volta plano Equilibrado, NDU, Win32Priority, IFEO, GPU e remove o helper. Apps removidos no Win11Debloat so voltam com ponto de restauracao.
