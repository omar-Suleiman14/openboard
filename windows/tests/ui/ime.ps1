# Types Japanese with the real Microsoft IME, as key presses, and says what each field did.
param([Parameter(Mandatory)][string]$App, [Parameter(Mandatory)][string]$Out, [string]$WinApp, [string]$Name = 'app')
$source = Get-Content (Join-Path $PSScriptRoot 'run.ps1') -Raw
$helpers = $source.Substring($source.IndexOf('$ErrorActionPreference'), $source.IndexOf('foreach ($theme in') - $source.IndexOf('$ErrorActionPreference'))
. ([scriptblock]::Create($helpers))
$script:theme = $Name
function Note([string]$text) { Write-Host "NOTE $script:theme $text" }
function Raw([string]$keys, [int]$ms = 400) { Ui send-keys $keys --via send-input | Out-Null; Start-Sleep -Milliseconds $ms }
# Letters as virtual keys, one at a time, so the IME sees a keyboard and not finished characters.
function Type-Keys([string]$letters, [int]$ms = 90) { foreach ($c in $letters.ToUpper().ToCharArray()) { Raw ('vk=0x{0:X2}' -f [int]$c) $ms } }
function Value([string]$id) { ((Ui get-value $id) -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 1).Trim() }
function Expect([bool]$ok, [string]$what) { if (-not $ok) { throw $what } }
function Doing { @(Agent tasks WEB --status 'In Progress') }
$folder = Join-Path $env:TEMP "openboard-ime-$([Guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force -Path $folder | Out-Null
$script:store = Join-Path $folder 'OpenBoard.sqlite'
$env:APP_STORE = $script:store; $env:APP_SEED = '1'; $env:APP_SET = 'appearance=light,launchPage=home'
$process = Start-Process -FilePath $exe -PassThru
$script:appId = "$($process.Id)"
Wait 'home-greeting' 30000
$process.Refresh(); $script:window = $process.MainWindowHandle.ToInt64().ToString()
[OpenBoardTests.Window]::ShowWindowAsync($process.MainWindowHandle, 3) | Out-Null
Start-Sleep -Seconds 1
Invoke-Ui 'spacebar-project-WEB'; Keys 'ctrl+2'; Wait 'board'
$script:real = $false

Step 'the IME composes from key presses' {
    Click 'lane-new-task-In Progress'; Wait 'new-task-field-In Progress'
    Raw 'vk=0x16'
    Type-Keys 'nihongo'
    Note "typed: $(Value 'new-task-field-In Progress')"
    Expect ((Value 'new-task-field-In Progress') -match 'にほんご') 'TEST NOT VALID: this is not what a Japanese keyboard gives'
    $script:real = $true
}
if ($script:real) {
    Step 'a new item: Enter accepts the word, the next one saves' {
        Raw 'space'; Note "converted: $(Value 'new-task-field-In Progress')"
        Raw 'enter' 800; Note "after Enter: $((Doing | ForEach-Object title) -join ' | ')"
        Expect ((Doing).Count -eq 1) 'accepting the word saved the item'
        Raw 'enter' 800; Note "after the second: $((Doing | ForEach-Object title) -join ' | ')"
        Expect ((Doing).Count -eq 2 -and (Doing | ForEach-Object title) -contains '日本語') 'the item was not saved as typed'
        Raw 'esc'
    }
    Step 'a new item: Escape ends the word, not the field' {
        Click 'lane-new-task-In Progress'; Wait 'new-task-field-In Progress'
        Type-Keys 'neko'; Raw 'esc' 600
        Expect ([bool](Ui search 'new-task-field-In Progress')) 'Escape closed the field'
        Wait 'new-task-field-In Progress' 1500
        Raw 'esc'; Raw 'esc'
    }
    Step 'notes: a sentence in several words, over existing Markdown' {
        Invoke-Ui 'card-WEB-7'; Wait 'panel-notes'
        Ui scroll-into-view 'panel-notes' | Out-Null
        Click 'Short bio, photo, and links to past work.'; Start-Sleep -Milliseconds 400
        Raw 'ctrl+end'; Raw 'enter'
        $before = (Agent show WEB-7).notes
        Type-Keys 'nihongo' 60; Raw 'space'; Raw 'enter' 300
        Type-Keys 'nihongo' 260; Raw 'space' 900; Raw 'enter' 300
        Start-Sleep -Seconds 4
        $after = (Agent show WEB-7).notes
        $added = $after.Substring([math]::Min($before.TrimEnd().Length, $after.Length)).Trim()
        Note "added: $added"
        Expect ($added -match '^日本語日本語$') "typed 日本語日本語 and got '$added'"
    }
    Step 'notes: a slow word while the app refreshes' {
        $before = (Agent show WEB-7).notes
        Raw 'enter'
        Type-Keys 'ni' 200
        Agent edit WEB-4 --priority low | Out-Null; Start-Sleep -Milliseconds 1500
        Type-Keys 'hongo' 200
        Start-Sleep -Milliseconds 2500
        Raw 'space'; Raw 'enter' 300; Start-Sleep -Seconds 4
        $added = (Agent show WEB-7).notes.Substring($before.TrimEnd().Length).Trim()
        Note "added: $added"
        Expect ($added -eq '日本語') "typed 日本語 and got '$added'"
    }
    Step 'panel title: accepting a word keeps it, once' {
        Invoke-Ui 'card-WEB-4'; Wait 'panel-title'
        Click 'panel-title'; Raw 'ctrl+a'
        Type-Keys 'nihongo' 250; Start-Sleep -Milliseconds 2600
        Note "saved while composing: $((Agent show WEB-4).title)"
        Raw 'space'; Raw 'enter' 300; Start-Sleep -Seconds 3
        Note "saved: $((Agent show WEB-4).title)"
        Expect ((Agent show WEB-4).title -eq '日本語') "the title is '$((Agent show WEB-4).title)'"
    }
    Step 'search: Enter accepts the word and keeps the palette open' {
        Keys 'ctrl+k'; Wait 'search-palette'; Click 'search-field'
        Type-Keys 'nihongo'; Raw 'space'; Raw 'enter' 700
        Note "query: $(Value 'search-field')"
        Expect ((Value 'search-field') -eq '日本語') "the query is '$(Value 'search-field')'"
        Raw 'esc'; Raw 'esc'
    }
    Step 'Project Settings: a new label' {
        Invoke-Ui 'menu-project'; Invoke-Ui 'command-project-settings'; Wait 'project-settings-name'
        Ui scroll-into-view 'project-settings-new-label' | Out-Null
        Click 'project-settings-new-label'
        Type-Keys 'nihongo'; Raw 'space'; Raw 'enter' 800
        $labels = @((Agent projects | Where-Object key -eq 'WEB').labels)
        Expect ($labels.Count -eq 3) "accepting the word added a label ($($labels.Count))"
        Raw 'esc'; Raw 'esc'
    }
    Step 'control: New Project, a field 130 does not guard' {
        Keys 'ctrl+shift+n'; Wait 'new-project-name'; Click 'new-project-name'
        Type-Keys 'nihongo'; Raw 'space'; Raw 'enter' 900
        Expect (@(Agent projects).Count -eq 3) 'accepting the word created the project'
    }
}
Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
if ($script:failures.Count) { Write-Host "$($script:failures.Count) failed in $Name" }
