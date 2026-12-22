# Types Japanese with the real Microsoft IME: Enter must accept the word, not save the field.
param([Parameter(Mandatory)][string]$App, [Parameter(Mandatory)][string]$Out, [string]$WinApp)
$source = Get-Content (Join-Path $PSScriptRoot 'run.ps1') -Raw
$helpers = $source.Substring($source.IndexOf('$ErrorActionPreference'), $source.IndexOf('foreach ($theme in') - $source.IndexOf('$ErrorActionPreference'))
. ([scriptblock]::Create($helpers))
function Note([string]$text) { Write-Host "NOTE $script:theme $text" }
function Raw([string]$keys) { Ui send-keys $keys --via send-input | Out-Null; Start-Sleep -Milliseconds 500 }
$script:theme = 'light'
$folder = Join-Path $env:TEMP "openboard-ime-$([Guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force -Path $folder | Out-Null
$script:store = Join-Path $folder 'OpenBoard.sqlite'
$env:APP_STORE = $script:store; $env:APP_SEED = '1'; $env:APP_SET = 'appearance=light,launchPage=home'
Get-WinUserLanguageList | ForEach-Object { Note "language $($_.LanguageTag) $($_.InputMethodTips -join ' ')" }
$process = Start-Process -FilePath $exe -PassThru
$script:appId = "$($process.Id)"
Wait 'home-greeting' 30000
$process.Refresh()
$script:window = $process.MainWindowHandle.ToInt64().ToString()
[OpenBoardTests.Window]::ShowWindowAsync($process.MainWindowHandle, 3) | Out-Null
Start-Sleep -Seconds 1
Invoke-Ui 'spacebar-project-WEB'; Keys 'ctrl+2'; Wait 'board'

Step '130 the input method really composes here' {
    Click 'lane-new-task-In Progress'; Wait 'new-task-field-In Progress'
    Raw 'vk=0x16'
    Raw 'n i h o n g o'
    Shot 'ime-composing' -Screen
    $value = (Ui get-value 'new-task-field-In Progress').Trim()
    Note "composing: $value"
    if ($value -match 'nihongo') { throw 'SKIP: the IME is not composing on this machine, so nothing was tested' }
    Raw 'space'
    Note "converted: $((Ui get-value 'new-task-field-In Progress').Trim())"
    Raw 'enter'
    Start-Sleep -Milliseconds 700
    $after = (Ui get-value 'new-task-field-In Progress').Trim()
    $made = @(Agent tasks WEB --status 'In Progress')
    Note "after accepting: field '$after', titles: $(($made | ForEach-Object title) -join ' | ')"
    if ($made.Count -ne 1) { throw 'accepting the word also saved the item' }
    Raw 'enter'
    Start-Sleep -Milliseconds 700
    $made = @(Agent tasks WEB --status 'In Progress')
    Note "after saving: $(($made | ForEach-Object title) -join ' | ')"
    if ($made.Count -ne 2) { throw 'the second Enter did not save the item' }
    Raw 'esc'
}
Step '130 the panel title keeps a word left half composed' {
    Invoke-Ui 'card-WEB-4'; Wait 'panel-title'
    Click 'panel-title'
    Raw 'ctrl+a'; Raw 'vk=0x16'; Raw 'k a n j i'
    Note "title while composing: $((Ui get-value 'panel-title').Trim())"
    Click 'panel-notes'
    Start-Sleep -Seconds 3
    Note "saved title: $((Agent show WEB-4).title)"
    if ((Agent show WEB-4).title -eq 'Fix the HTTPS redirect loop') { throw 'the composed title was lost' }
}
Step '130 notes keep composed text' {
    Raw 'vk=0x16'; Raw 'n i h o n'; Raw 'enter'
    Start-Sleep -Seconds 3
    $notes = (Agent show WEB-4).notes
    Note "saved notes: $notes"
    if (-not $notes) { throw 'the composed notes were lost' }
}
Step '130 control: the New Project name has no guard' {
    Keys 'ctrl+shift+n'; Wait 'new-project-name'
    Click 'new-project-name'
    Raw 'vk=0x16'; Raw 'n i w a'
    Note "name while composing: $((Ui get-value 'new-project-name').Trim())"
    Raw 'space'; Raw 'enter'; Start-Sleep -Milliseconds 900
    $count = @(Agent projects).Count
    Note "projects after accepting the word: $count (3 before)"
    if ($count -ne 3) { throw 'accepting the word created the project' }
    Raw 'esc'
}
Step '130 a new label in Project Settings' {
    Invoke-Ui 'spacebar-project-WEB'
    Invoke-Ui 'menu-project'; Invoke-Ui 'command-project-settings'; Wait 'project-settings-name'
    Ui scroll-into-view 'project-settings-new-label' | Out-Null
    Click 'project-settings-new-label'
    Raw 'vk=0x16'; Raw 'a k a'; Raw 'space'; Raw 'enter'; Start-Sleep -Milliseconds 900
    $labels = @((Agent projects | Where-Object key -eq 'WEB').labels)
    Note "labels after accepting the word: $($labels.Count) (3 before)"
    if ($labels.Count -ne 3) { throw 'accepting the word added the label' }
    Raw 'enter'; Start-Sleep -Milliseconds 900
    $labels = @((Agent projects | Where-Object key -eq 'WEB').labels)
    if ($labels.Count -ne 4) { throw "the second Enter did not add the label: $($labels.Count)" }
    Raw 'esc'
}
Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
if ($script:failures.Count) { exit 1 }
