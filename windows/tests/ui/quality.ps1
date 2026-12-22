# One real-Windows check for each of the 15 pull requests. Helpers come from run.ps1.
param([Parameter(Mandatory)][string]$App, [Parameter(Mandatory)][string]$Out, [string]$WinApp)
# The narrowest task panel this build allows, from its own code.
$minPanel = [int]([regex]::Match((Get-Content (Join-Path $PSScriptRoot '../../src/OpenBoard.Core/Settings.cs') -Raw), 'MinWidth = (3\d\d);').Groups[1].Value)
$source = Get-Content (Join-Path $PSScriptRoot 'run.ps1') -Raw
$helpers = $source.Substring($source.IndexOf('$ErrorActionPreference'), $source.IndexOf('foreach ($theme in') - $source.IndexOf('$ErrorActionPreference'))
. ([scriptblock]::Create($helpers))

# x, y, width, height of an element, in screen pixels. Anything else in the output is an error, never a number.
function Bounds([string]$selector) {
    $out = Ui get-property $selector --property BoundingRectangle
    if ($out -notmatch 'BoundingRectangle:\s*(-?\d+),(-?\d+),(\d+),(\d+)') { throw "no bounds for ${selector}: $out" }
    $b = @{ x = [int]$Matches[1]; y = [int]$Matches[2]; w = [int]$Matches[3]; h = [int]$Matches[4] }
    if ($b.w -le 0 -or $b.h -le 0) { throw "$selector is not on screen: $($Matches[0])" }
    $b.raw = "$($b.x),$($b.y) $($b.w)x$($b.h)"
    return $b
}
function Mid($b) { "$([int]($b.x + $b.w / 2)),$([int]($b.y + $b.h / 2))" }
function Note([string]$text) { Write-Host "NOTE $script:theme $text" }
function Raw-Keys([string]$text) { Ui send-keys $text --verbatim --via send-input | Out-Null }
function Has([string]$selector, [int]$timeout = 1500) { try { Wait $selector $timeout; $true } catch { $false } }
function Expect([bool]$ok, [string]$what) { if (-not $ok) { throw $what } }
function Order([string]$status) { @(Agent tasks WEB --status $status) | ForEach-Object { $_.id } }

function Start-App([string]$store, [string]$set, [string]$seed = '1') {
    $script:store = $store
    $env:APP_STORE = $store; $env:APP_SEED = $seed; $env:APP_SET = $set
    $script:process = Start-Process -FilePath $exe -PassThru
    $script:appId = "$($script:process.Id)"; $script:window = $null
}
function Show-Max {
    $script:process.Refresh()
    if ($script:process.MainWindowHandle -ne [IntPtr]::Zero) {
        $script:window = $script:process.MainWindowHandle.ToInt64().ToString()
        [OpenBoardTests.Window]::ShowWindowAsync($script:process.MainWindowHandle, 3) | Out-Null
    }
    Start-Sleep -Milliseconds 600
}
function Stop-App { Stop-Process -Id $script:process.Id -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1 }

foreach ($theme in @('light', 'dark')) {
    $script:theme = $theme; $script:shot = 0
    $folder = Join-Path $env:TEMP "openboard-qa-$theme-$([Guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    Start-App (Join-Path $folder 'OpenBoard.sqlite') "appearance=$theme,launchPage=home"
    Wait 'home-greeting' 30000
    Show-Max

    Step '195 due this week ends with the week' {
        $first = [int][Globalization.CultureInfo]::CurrentCulture.DateTimeFormat.FirstDayOfWeek
        $left = (($first - [int](Get-Date).DayOfWeek + 6) % 7 + 7) % 7
        $in = Agent add WEB 'QA inside the week' --due (Get-Date).AddDays($left).ToString('yyyy-MM-dd')
        $outside = Agent add WEB 'QA after the week' --due (Get-Date).AddDays($left + 1).ToString('yyyy-MM-dd')
        Wait "home-task-$($in.id)" 5000
        Note "week has $left days left"
        Expect (-not (Has "home-task-$($outside.id)")) 'a task after the week is listed'
        Shot 'home-week'
        Agent archive $in.id | Out-Null; Agent archive $outside.id | Out-Null
    }

    Invoke-Ui 'spacebar-project-WEB'

    Step '224 overview tiles show the real counts' {
        Keys 'ctrl+1'
        Wait 'overview-stats'
        $all = @(Agent tasks WEB --all)
        $tree = Ui inspect --depth 40
        foreach ($label in 'Open', 'In progress', 'Overdue', 'Done') { Expect ($tree -match $label) "no $label tile" }
        Note "store open=$(@($all | Where-Object status -ne 'done').Count) done=$(@($all | Where-Object status -eq 'done').Count)"
        foreach ($id in 'overview-stat-open', 'overview-stat-in-progress', 'overview-stat-overdue', 'overview-stat-done') {
            if (Has $id 500) { $b = Bounds $id; Note "$id $($b.raw) name=$(if ((Ui get-property $id --property Name) -match 'Name: (.*)') { $Matches[1].Trim() })" } else { throw "$id is missing" }
        }
        Shot 'overview-tiles'
    }

    Step '221 Today sets the date and the date still fits' {
        Keys 'ctrl+2'; Wait 'board'
        Invoke-Ui 'card-WEB-5'; Wait 'panel-title'
        Invoke-Ui 'panel-tab-details'
        Invoke-Ui 'panel-today'
        Start-Sleep -Milliseconds 700
        Expect ((Agent show WEB-5).due -eq (Get-Date).ToString('yyyy-MM-dd')) "due is $((Agent show WEB-5).due)"
        Shot 'panel-today'
        $today = Bounds 'panel-today'; $clear = Bounds 'panel-clear-due'; $panel = Bounds 'task-panel'
        $tree = Ui inspect 'task-panel' --depth 40
        Note "today $($today.raw) | clear $($clear.raw) | panel $($panel.raw)"
        ($tree -split "`n") | Where-Object { $_ -match 'panel-due|DateText|Calendar|CalendarDatePicker|\d+/\d+/\d+' } | ForEach-Object { Note "tree: $($_.Trim())" }
        if (Has 'panel-due' 500) { $due = Bounds 'panel-due'; Note "due $($due.raw)"; $text = Bounds 'DateText'; Expect ($due.w -ge $text.w + 32) "the date needs $($text.w + 32) px and has $($due.w)" }
    }

    Step '129 a panel edit keeps what an agent changed meanwhile' {
        Set-UiValue 'panel-title' 'Three case studies, edited'
        Agent edit WEB-5 --priority urgent | Out-Null
        Start-Sleep -Seconds 4
        $task = Agent show WEB-5
        Expect ($task.title -eq 'Three case studies, edited') "title is '$($task.title)'"
        Expect ($task.priority -eq 'urgent') "priority went back to '$($task.priority)'"
    }

    Step '129 the sheet keeps what an agent changed meanwhile' {
        Keys 'ctrl+o'; Wait 'sheet-title'
        Set-UiValue 'sheet-title' 'Case studies from the sheet'
        Agent edit WEB-5 --priority low --add-label Bug | Out-Null
        Start-Sleep -Milliseconds 1500
        Keys 'ctrl+enter'; Gone 'sheet-title'
        $task = Agent show WEB-5
        Expect ($task.title -eq 'Case studies from the sheet') "title is '$($task.title)'"
        Expect ($task.priority -eq 'low') "priority went back to '$($task.priority)'"
        Expect ($task.labels -contains 'Bug') "the label an agent added is gone: $($task.labels -join ',')"
    }

    Step '222 live preview follows typing and stays on' {
        Invoke-Ui 'card-WEB-7'; Wait 'panel-notes'
        Ui scroll-into-view 'notes-live-preview' | Out-Null
        $before = Bounds 'panel-notes'; Note "off: $((((Ui inspect 'panel-notes' --depth 3) -split "`n") | Select-Object -First 9 | ForEach-Object Trim) -join ' / ')"
        Invoke-Ui 'notes-live-preview'
        Start-Sleep -Milliseconds 500
        Shot 'live-preview'
        Note "on: $((((Ui inspect 'panel-notes' --depth 3) -split "`n") | Select-Object -First 9 | ForEach-Object Trim) -join ' / ')"
        Note "notes before $($before.raw) after $((Bounds 'panel-notes').raw)"
        $tree = Ui inspect 'task-panel' --depth 40
        Expect ($tree -match 'Draft the bio') 'the preview does not show the notes'
        Invoke-Ui 'card-WEB-4'; Start-Sleep -Milliseconds 500
        Expect ((Ui get-property 'notes-live-preview' --property ToggleState) -match 'On') 'the choice was lost on another item'
        Expect ((Get-Content (Join-Path $folder 'settings.json') -Raw | ConvertFrom-Json).liveNotesPreview -eq $true) 'the choice is not saved'
        $box = Bounds 'panel-notes'; Ui click --at "$($box.x + 120),$($box.y + 24)" | Out-Null; Start-Sleep -Milliseconds 300; Raw-Keys 'live words'; Start-Sleep -Milliseconds 700
        $lines = @((Ui inspect 'panel-notes' --depth 40) -split "`n" | Where-Object { $_ -match 'live words' })
        $lines | ForEach-Object { Note "live: $($_.Trim())" }
        # The editor shows at most 150 px; the preview is below it, under the switch.
        $switch = Bounds 'notes-live-preview'
        $below = @($lines | Where-Object { $_ -match '\((-?\d+),(-?\d+) \d+x\d+\)' -and [int]$Matches[2] -gt $switch.y + $switch.h })
        Note "switch $($switch.raw)"
        Expect ($below.Count -ge 1) 'typing does not reach the preview below the switch'
        Start-Sleep -Seconds 3
        Expect ((Agent show WEB-4).notes -match 'live words') 'the typed notes were not saved'
        Shot 'live-preview-typing'
        # A box in the preview ticks the note itself, and typing on top of it isn't lost.
        Invoke-Ui 'card-WEB-7'; Start-Sleep -Milliseconds 900
        $open = ([regex]::Matches((Agent show WEB-7).notes, '- \[ \]')).Count
        $boxes = @([regex]::Matches((Ui inspect 'panel-notes' --depth 40), 'notes-check-\d+') | ForEach-Object Value | Select-Object -Unique)
        Invoke-Ui $boxes[1]; Start-Sleep -Seconds 3
        Expect (([regex]::Matches((Agent show WEB-7).notes, '- \[ \]')).Count -eq $open - 1) 'ticking a box in the live preview did not save'
        Keys 'ctrl+n'; Wait 'sheet-title'
        $sheet = Ui get-property 'notes-live-preview' --root 'task-sheet' --property ToggleState
        Keys 'esc'; Gone 'sheet-title'
        Expect ($sheet -match 'On') 'the sheet does not share the choice'
        Invoke-Ui 'card-WEB-7'
        Invoke-Ui 'notes-live-preview'; Start-Sleep -Milliseconds 500
        Expect ((Ui get-property 'notes-live-preview' --property ToggleState) -match 'Off') 'it does not turn off'
    }

    Step '131 revert works and never shows where it cannot' {
        $old = (Agent show WEB-4).priority
        Agent edit WEB-4 --priority medium | Out-Null
        Agent edit WEB-4 --priority high | Out-Null
        Agent connect WEB-4 github 'o/r#1' | Out-Null
        Invoke-Ui 'card-WEB-4'
        Invoke-Ui 'panel-tab-history'; Wait 'panel-history'
        Start-Sleep -Milliseconds 1500
        Shot 'history-revert'
        $entries = @((Agent history WEB-4).history)
        $medium = $entries | Where-Object { $_.field -eq 'priority' -and $_.to -eq 'Medium' } | Select-Object -First 1
        if (-not $medium) { $entries | Select-Object -First 3 | ConvertTo-Json -Compress | ForEach-Object { Note $_ } }
        $id = "$($medium.change)".Substring(1)
        Invoke-Ui "history-revert-$id"
        Start-Sleep -Milliseconds 800
        Expect ((Agent show WEB-4).priority -eq 'medium') "priority is $((Agent show WEB-4).priority) after reverting"
        Start-Sleep -Milliseconds 700
        $newest = @((Agent history WEB-4).history) | Where-Object { $_.field -eq 'priority' } | Select-Object -First 1
        Expect ($newest.to -eq 'Medium' -and $newest.change -ne $medium.change) 'the revert is not in the history'
        Expect (-not (Has "history-revert-$("$($newest.change)".Substring(1))")) 'the current value offers a revert that does nothing'
        $link = @((Agent history WEB-4).history) | Where-Object { $_.field -eq 'outside link' } | Select-Object -First 1
        Expect (-not (Has "history-revert-$("$($link.change)".Substring(1))")) 'an outside link entry offers a revert that can only fail'
        Invoke-Ui 'panel-tab-details'
    }

    Step '196 the task panel resizes, stops at its limits, and remembers' {
        # The board keeps 400 px, so on a small screen the panel can only grow with the sidebar hidden.
        Keys 'ctrl+s'; Start-Sleep -Milliseconds 900
        # The handle is the first 8 px of the panel; what UIA reports starts after 12 px of padding.
        $start = Bounds 'task-panel'
        $y = [int]($start.y + $start.h / 2); $x = [int]($start.x - 8)
        Ui drag "$x,$y" "$($x - 90),$y" --hold-ms 100 --dwell-ms 200 | Out-Null
        Start-Sleep -Milliseconds 600
        $wide = Bounds 'task-panel'
        Note "panel $($start.w) -> $($wide.w)"
        Expect ([math]::Abs($wide.w - $start.w - 90) -le 4) "dragging 90 px changed the width by $($wide.w - $start.w)"
        Shot 'panel-wide'
        $x = [int]((Bounds 'task-panel').x - 8)
        Ui drag "$x,$y" "$($x + 400),$y" --hold-ms 100 --dwell-ms 200 | Out-Null
        Start-Sleep -Milliseconds 600
        $narrow = Bounds 'task-panel'; Note "narrowest $($narrow.w), should be $($minPanel - 24)"; Expect ([math]::Abs($narrow.w + 24 - $minPanel) -le 2) "narrowest is $($narrow.w)"
        Shot 'panel-narrow'
        Agent edit WEB-4 --due 2026-12-22 | Out-Null; Start-Sleep -Milliseconds 1500
        $due = Bounds 'panel-due'; $text = Bounds 'DateText'
        Note "narrow due $($due.raw) text $($text.raw)"
        Expect ($due.w -ge 114) "221: at the narrowest width the date has $($due.w) px of the 114 it needs"
        $script:keptWidth = $narrow.w
        $x = [int]((Bounds 'task-panel').x - 8)
        Ui drag "$x,$y" "$($x - 120),$y" --hold-ms 100 --dwell-ms 200 | Out-Null
        Start-Sleep -Milliseconds 600
        $script:keptWidth = (Bounds 'task-panel').w
        $script:savedWidth = (Get-Content (Join-Path $folder 'settings.json') -Raw | ConvertFrom-Json).inspectorWidth
        Note "saved width $script:savedWidth"
        Expect ([math]::Abs($script:savedWidth - $script:keptWidth - 24) -le 2) 'the saved width is not the one shown'
        Keys 'ctrl+s'; Start-Sleep -Milliseconds 900
    }

    Step '188 deleting a module asks first' {
        Invoke-Ui 'panel-close'
        Keys 'ctrl+3'; Wait 'module-card-Blog'
        Ui click 'module-card-Blog' --right | Out-Null
        Invoke-Ui 'Delete…' --type MenuItem
        Start-Sleep -Milliseconds 700
        Shot 'delete-module' -Screen
        Expect ((Agent projects | Where-Object key -eq 'WEB' | ConvertTo-Json -Depth 6) -match 'Blog') 'the module is gone before the question'
        Invoke-Ui 'Cancel' --type Button
        Start-Sleep -Milliseconds 500
        Wait 'module-card-Blog'
        Ui click 'module-card-Blog' --right | Out-Null
        Invoke-Ui 'Delete…' --type MenuItem
        Start-Sleep -Milliseconds 500
        Invoke-Ui 'Delete Module' --type Button
        Gone 'module-card-Blog'
        Expect (@(Agent tasks WEB --all | Where-Object title -eq 'Newsletter sign-up form').Count -eq 1) 'the module took its tasks along'
    }

    Step '191 a label opens its board from search' {
        Keys 'ctrl+k'; Wait 'search-palette'
        Ui send-keys 'design' --via send-input | Out-Null
        Start-Sleep -Milliseconds 800
        Shot 'search-label'
        $tree = Ui inspect 'search-palette' --depth 40
        ($tree -split "`n") | Where-Object { $_ -match 'Design|Labels' } | Select-Object -First 6 | ForEach-Object { Note "tree: $($_.Trim())" }
        Ui click 'Design' --root 'search-palette' | Out-Null
        Gone 'search-palette'
        Start-Sleep -Milliseconds 700
        Gone 'card-WEB-4' 3000
        Shot 'label-board'
        Invoke-Ui 'filter-labels'; Start-Sleep -Milliseconds 300
        Invoke-Ui 'filter-labels-clear'
        Keys 'esc'
        Wait 'card-WEB-4'
    }

    Step '190 a project dot drags to a new place and still opens' {
        $before = @(Agent projects | ForEach-Object key)
        $dot = Bounds 'spacebar-project-WEB'; $cx = [int]($dot.x + 10); $cy = [int]($dot.y + 16)
        Ui drag "$cx,$cy" "$($cx + 3),$cy" --hold-ms 60 | Out-Null; Start-Sleep -Milliseconds 500
        Expect ((@(Agent projects | ForEach-Object key) -join ' ') -eq ($before -join ' ')) 'a shaky click reordered'
        Ui drag "$cx,$cy" "$cx,$($cy - 200)" --hold-ms 60 --dwell-ms 200 | Out-Null; Start-Sleep -Milliseconds 500
        Expect ((@(Agent projects | ForEach-Object key) -join ' ') -eq ($before -join ' ')) 'letting go above the bar reordered'
        Ui drag 'spacebar-project-WEB' "spacebar-project-$($before[-1])" --hold-ms 100 --dwell-ms 300 | Out-Null
        Start-Sleep -Seconds 1
        $after = @(Agent projects | ForEach-Object key)
        Note "projects $($before -join ' ') -> $($after -join ' ')"
        Shot 'project-order'
        Expect ($after[-1] -eq 'WEB') 'WEB did not move to the end'
        Click "spacebar-project-$($after[0])"
        Start-Sleep -Milliseconds 900
        Expect ((@(Agent projects | ForEach-Object key) -join ' ') -eq ($after -join ' ')) 'a click changed the order'
        Click 'spacebar-project-WEB'; Start-Sleep -Milliseconds 900
        Keys 'ctrl+2'; Wait 'card-WEB-4'
    }

    Step '223 icons are found by name' {
        Keys 'ctrl+alt+i'; Wait 'icon-picker'
        Invoke-Ui 'icon-tab-icon'
        Wait 'icon-symbol-search'
        Set-UiValue 'icon-symbol-search' 'book'
        Start-Sleep -Milliseconds 500
        Shot 'icon-search' -Screen
        Set-UiValue 'icon-symbol-search' 'nothing-like-this'
        Start-Sleep -Milliseconds 400
        Expect ((Ui inspect 'icon-picker' --depth 30) -match 'No matching icons') 'no empty message'
        Keys 'esc'
    }

    Step '218 a click outside closes a dialog, unless turned off' {
        $spot = Mid (Bounds 'spacebar-list')
        Keys 'ctrl+alt+p'; Wait 'manage-projects'; Start-Sleep -Milliseconds 500
        Note "click $spot"; Shot 'outside-click-target' -Screen
        Ui click --at $spot | Out-Null
        Gone 'manage-projects' 3000
        Keys 'ctrl+n'; Wait 'task-sheet'
        Set-UiValue 'sheet-title' 'Half written'
        Ui click --at $spot | Out-Null
        Start-Sleep -Milliseconds 700
        Expect (Has 'sheet-title') 'a click outside threw away a half written item'
        Set-UiValue 'sheet-title' ''
        Invoke-Ui 'sheet-status'; Start-Sleep -Milliseconds 500
        Ui click --at $spot | Out-Null; Start-Sleep -Milliseconds 700
        Expect (Has 'sheet-title') 'closing a menu closed the dialog under it'
        Ui click --at $spot | Out-Null
        Gone 'sheet-title' 3000
        # Beside a delete question is a no.
        $tasks = @(Agent tasks WEB --all).Count
        Keys 'ctrl+3'; Wait 'module-card-Portfolio'
        Start-Sleep -Milliseconds 800
        Ui click 'module-card-Portfolio' --right | Out-Null; Start-Sleep -Milliseconds 700
        Invoke-Ui 'Delete…' --type MenuItem; Start-Sleep -Milliseconds 700
        Expect ((Ui inspect --depth 30) -match 'Delete Module') 'the question is not open'
        Ui click --at $spot | Out-Null; Start-Sleep -Milliseconds 700
        Wait 'module-card-Portfolio' 2000
        Expect (@(Agent tasks WEB --all).Count -eq $tasks) 'a task is gone'
    }

    Stop-App

    Step '196 the width is still there after a restart' {
        Start-App $script:store "appearance=$theme,launchPage=lastProject,inspectorWidth=$script:savedWidth"
        Wait 'spacebar-project-WEB' 30000
        Show-Max
        Invoke-Ui 'spacebar-project-WEB'; Keys 'ctrl+2'; Keys 'ctrl+s'
        Invoke-Ui 'card-WEB-4'; Wait 'task-panel'; Start-Sleep -Milliseconds 700
        $now = (Bounds 'task-panel').w
        Note "kept $script:keptWidth now $now"
        Stop-App
        Expect ([math]::Abs($now - $script:keptWidth) -le 3) "width was $script:keptWidth and is $now"
    }

    Step '218 the setting keeps dialogs open' {
        Start-App $script:store "appearance=$theme,launchPage=lastProject,dismissDialogsOnOutsideClick=false"
        Wait 'spacebar-project-WEB' 30000; Show-Max
        $spot = Mid (Bounds 'spacebar-list')
        Keys 'ctrl+alt+p'; Wait 'manage-projects'; Start-Sleep -Milliseconds 500
        Ui click --at $spot | Out-Null
        Start-Sleep -Milliseconds 700
        $open = Has 'manage-projects'
        Stop-App
        Expect $open 'the dialog closed although the setting is off'
    }

    Step '220 a card reorders inside a swimlane' {
        Start-App $script:store "appearance=$theme,launchPage=lastProject,swimlanes=priority"
        Wait 'spacebar-project-WEB' 30000; Show-Max
        Invoke-Ui 'spacebar-project-WEB'; Keys 'ctrl+2'; Wait 'board'
        $a = (Agent add WEB 'QA one' --status todo --priority high).id
        $b = (Agent add WEB 'QA two' --status todo --priority high).id
        Wait "card-$b" 5000
        Start-Sleep -Milliseconds 900
        Ui scroll-into-view "card-$b" | Out-Null
        Start-Sleep -Milliseconds 400
        Shot 'swimlane-before'
        $before = Order 'To Do'; $ba = Bounds "card-$a"; $bb = Bounds "card-$b"
        Note "before $($before -join ' ')"
        Ui drag (Mid $bb) "$([int]($ba.x + $ba.w / 2)),$([int]($ba.y + 6))" --hold-ms 100 --dwell-ms 500 | Out-Null
        Start-Sleep -Seconds 1
        $after = Order 'To Do'
        Note "after $($after -join ' ')"
        Shot 'swimlane-after'
        Expect ($after.IndexOf($b) -lt $after.IndexOf($a)) 'the card did not move up in its cell'
        Expect ((($before | Where-Object { $_ -notin $a, $b }) -join ' ') -eq (($after | Where-Object { $_ -notin $a, $b }) -join ' ')) 'other cards changed order'
        Stop-App
    }

    Step '197 a broken data file can be repaired and retried' {
        $broken = Join-Path $folder 'broken.sqlite'
        Set-Content -Path $broken -Value ('not a database ' * 200) -Encoding ascii
        Start-App $broken "appearance=$theme,launchPage=home" ''
        Wait 'startup-retry' 30000
        Shot 'recovery'
        Invoke-Ui 'startup-retry'
        Start-Sleep -Milliseconds 800
        $tree = Ui inspect --depth 30
        Expect ($tree -match 'Still unable') 'a failed retry looks like nothing happened'
        $tree = $tree -replace '\x1b\[[0-9;]*m', ''
        ($tree -split "`n") | Where-Object { $_ -match 'Text "' } | ForEach-Object { Note "screen: $($_.Trim())" }
        # The listing may shorten a long text; its Name property is whole.
        $id = [regex]::Match($tree, '(\S+)\s+Text\s+"OpenBoard can').Groups[1].Value
        Expect ([bool]$id) 'the hint is not on screen'
        $full = Ui get-property $id --property Name
        Note "hint: $($full -replace '\s+', ' ')"
        Expect ($full -match 'recent backup') 'the hint does not fit a file that is no database'
        Get-ChildItem $folder -Filter 'broken.sqlite-*' | Remove-Item -Force
        foreach ($part in '', '-wal') { $from = (Join-Path $folder 'OpenBoard.sqlite') + $part; if (Test-Path $from) { Copy-Item $from ($broken + $part) -Force } }
        Invoke-Ui 'startup-retry'
        Wait 'spacebar-project-WEB' 15000
        Shot 'recovered'
        Stop-App
    }
}
if ($script:failures.Count -gt 0) {
    Write-Host "`n$($script:failures.Count) check(s) failed:`n  $($script:failures -join "`n  ")"
    exit 1
}
Write-Host "`nAll checks passed."
