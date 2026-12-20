# genera-readme.ps1
# Legge progetti.txt + README.template.md e scrive README.md.
# Funziona con PowerShell di Windows e con quello di GitHub Actions.
# Uso su Windows:  powershell -ExecutionPolicy Bypass -File genera-readme.ps1
# (Questo file usa solo caratteri ASCII apposta: le emoji stanno nei file di testo.)

$ErrorActionPreference = 'Stop'
$cartella  = $PSScriptRoot
$utf8      = New-Object System.Text.UTF8Encoding $false
$UTENTE    = 'Lucytek'

function Get-Emoji([int[]]$codici) { ($codici | ForEach-Object { [char]::ConvertFromUtf32($_) }) -join '' }
$STATI = @{
    'attivo'      = Get-Emoji 0x1F7E2
    'pianificato' = Get-Emoji 0x1F535
    'pausa'       = Get-Emoji 0x1F7E1
    'concluso'    = Get-Emoji 0x2611, 0xFE0F
}
$LUCCHETTO = Get-Emoji 0x1F512
$PUNTO     = [string][char]0xB7
$MESI = 'gennaio','febbraio','marzo','aprile','maggio','giugno','luglio','agosto','settembre','ottobre','novembre','dicembre'

function Stop-ConErrore([string]$msg) { Write-Host "ERRORE: $msg" -ForegroundColor Red; exit 1 }
function ConvertTo-Html([string]$t) { $t.Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;') }
function Get-NomeBadge([string]$ling) { 'badges/' + $ling.ToLower().Replace('#','sharp').Replace('+','plus').Replace(' ','-') + '.svg' }

# ---------- 1. Leggo progetti.txt ----------
$righe = [System.IO.File]::ReadAllLines((Join-Path $cartella 'progetti.txt'), $utf8)
$categorie = New-Object System.Collections.ArrayList
$arrivi    = New-Object System.Collections.ArrayList
$altri     = @()
$corrente  = $null
$cat       = $null

for ($i = 0; $i -lt $righe.Count; $i++) {
    $r = $righe[$i].Trim()
    if ($r -eq '' -or $r.StartsWith('#')) { continue }
    $pos = $r.IndexOf(':')
    if ($pos -lt 1) { Stop-ConErrore "riga $($i+1): manca 'chiave: valore' -> $r" }
    $k = $r.Substring(0, $pos).Trim().ToLower()
    $v = $r.Substring($pos + 1).Trim()
    switch ($k) {
        'altri-linguaggi' { $altri = @($v -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        'categoria' {
            $cat = [ordered]@{ nome = $v; lista = ''; descrizione = ''; progetti = (New-Object System.Collections.ArrayList); riga = $i+1 }
            [void]$categorie.Add($cat); $corrente = $cat
        }
        'progetto' {
            if (-not $cat) { Stop-ConErrore "riga $($i+1): 'progetto' prima di qualsiasi 'categoria'" }
            $p = [ordered]@{ nome = $v; repo = ''; linguaggio = ''; descrizione = ''; stato = ''; privato = $false; riga = $i+1 }
            [void]$cat.progetti.Add($p); $corrente = $p
        }
        'arrivo' {
            $a = [ordered]@{ nome = $v; data = ''; descrizione = ''; riga = $i+1 }
            [void]$arrivi.Add($a); $corrente = $a
        }
        default {
            if (-not $corrente) { Stop-ConErrore "riga $($i+1): '$k' non appartiene a nessun progetto o categoria" }
            if (-not $corrente.Contains($k)) { Stop-ConErrore "riga $($i+1): chiave sconosciuta '$k' (scritta giusta?)" }
            # privato: accetta si / yes / true / 1
            if ($k -eq 'privato') { $corrente.privato = ($v -match '^(s|y|true|1)') }
            else { $corrente[$k] = $v }
        }
    }
}

# Controlli
foreach ($c in $categorie) {
    foreach ($p in $c.progetti) {
        foreach ($campo in 'repo','linguaggio','descrizione','stato') {
            if (-not $p[$campo]) { Stop-ConErrore "progetto '$($p.nome)' (riga $($p.riga)): manca '$campo'" }
        }
        $p.stato = $p.stato.ToLower()
        if (-not $STATI.ContainsKey($p.stato)) { Stop-ConErrore "progetto '$($p.nome)' (riga $($p.riga)): stato '$($p.stato)' non valido. Usa: attivo, pianificato, pausa, concluso" }
    }
}

# Colori dei badge: sfondo e testo, come quelli gia' presenti nella cartella badges.
$BLU   = '#388bfd', '#4493f8'
$VERDE = '#2ea043', '#3fb950'

function New-BadgeSvg([string]$testo, [string[]]$colori) {
    $w = [math]::Ceiling($testo.Length * 7.6 + 24)
    $x = ($w / 2).ToString([Globalization.CultureInfo]::InvariantCulture)
    "<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$w`" height=`"26`" viewBox=`"0 0 $w 26`">" +
    "<rect width=`"$w`" height=`"26`" rx=`"13`" fill=`"$($colori[0])`" fill-opacity=`"0.2`"/>" +
    "<text x=`"$x`" y=`"18`" text-anchor=`"middle`" font-family=`"-apple-system,Segoe UI,Helvetica,Arial,sans-serif`" " +
    "font-size=`"14`" font-weight=`"500`" fill=`"$($colori[1])`">$(ConvertTo-Html $testo)</text></svg>"
}

# Un badge che manca viene creato: altrimenti su GitHub si vedrebbe un'immagine rotta.
$badgeCreati = New-Object System.Collections.ArrayList
function Get-Badge([string]$file, [string]$alt, [string[]]$colori) {
    $percorso = Join-Path $cartella $file
    if (-not (Test-Path $percorso)) {
        [void](New-Item -ItemType Directory -Force (Split-Path $percorso))
        [System.IO.File]::WriteAllText($percorso, (New-BadgeSvg $alt $colori), $utf8)
        [void]$badgeCreati.Add($file)
    }
    "<img src=`"$file`" alt=`"$alt`">"
}

# ---------- 2. Sezione "In arrivo" ----------
$inArrivo = ($arrivi | ForEach-Object {
    $data = if ($_.data) { " $PUNTO <code>$(ConvertTo-Html $_.data)</code>" } else { '' }
    "<table><tr><td width=`"1280`"><b>$(ConvertTo-Html $_.nome)</b> $PUNTO $($STATI['pianificato'])$data<br>$(ConvertTo-Html $_.descrizione)</td></tr></table>"
}) -join "`n"
if (-not $inArrivo) { $inArrivo = '<i>Niente in arrivo per ora</i>' }

# ---------- 3. Tabella progetti ----------
$t = New-Object System.Collections.ArrayList
[void]$t.Add('<table>')
[void]$t.Add('<tr><th width="400">Categoria</th><th width="280">Progetto</th><th width="500">Descrizione</th><th width="100">Stato</th></tr>')
$primo = $true
foreach ($c in $categorie) {
    if (-not $primo) { [void]$t.Add('<tr><td colspan="4"></td></tr>') }
    $primo = $false

    # badge: linguaggi usati nella categoria (in ordine) + numero di attivi
    $linguaggi = @($c.progetti | ForEach-Object { $_.linguaggio } | Select-Object -Unique)
    $attivi    = @($c.progetti | Where-Object { $_.stato -eq 'attivo' }).Count
    $badge = @($linguaggi | ForEach-Object { Get-Badge (Get-NomeBadge $_) $_ $BLU })
    if ($attivi -gt 0) {
        $testo = if ($attivi -eq 1) { '1 attivo' } else { "$attivi attivi" }
        $badge += Get-Badge "badges/attivi-$attivi.svg" $testo $VERDE
    }

    $titolo = "<b>$(ConvertTo-Html $c.nome)</b>"
    if ($c.lista) { $titolo = "<a href=`"https://github.com/stars/$UTENTE/lists/$($c.lista)`">$titolo</a>" }
    $cellaCat = "$titolo<br><sub>$(ConvertTo-Html $c.descrizione)</sub><br><br>$($badge -join ' ')"

    $n = $c.progetti.Count
    if ($n -eq 0) {
        [void]$t.Add("<tr><td width=`"400`" valign=`"top`">$cellaCat</td><td colspan=`"3`"><i>Nessun progetto per ora</i></td></tr>")
        continue
    }
    for ($j = 0; $j -lt $n; $j++) {
        $p = $c.progetti[$j]
        $nome = "<a href=`"https://github.com/$UTENTE/$($p.repo)`">$(ConvertTo-Html $p.nome)</a>"
        if ($p.privato) { $nome += " $LUCCHETTO" }
        $riga = '<tr>'
        if ($j -eq 0) { $riga += "<td width=`"400`" rowspan=`"$n`" valign=`"top`">$cellaCat</td>" }
        $riga += "<td width=`"280`">$nome</td><td width=`"500`">$(ConvertTo-Html $p.descrizione)</td><td width=`"100`" align=`"center`">$($STATI[$p.stato])</td></tr>"
        [void]$t.Add($riga)
    }
}
[void]$t.Add('</table>')
$progetti = $t -join "`n"

# ---------- 4. Linguaggi (dal piu' usato) ----------
$tutti = @($categorie | ForEach-Object { $_.progetti } | ForEach-Object { $_.linguaggio })
$ordine = @($tutti | Select-Object -Unique)
$conteggi = @{}; foreach ($l in $tutti) { $conteggi[$l] = 1 + [int]$conteggi[$l] }
$ordinati = @(for ($x = 0; $x -lt $ordine.Count; $x++) {
    [pscustomobject]@{ nome = $ordine[$x]; n = $conteggi[$ordine[$x]]; pos = $x }
}) | Sort-Object @{e='n';Descending=$true}, @{e='pos';Descending=$false} | ForEach-Object { $_.nome }
$elenco = @($ordinati) + @($altri | Where-Object { $ordine -notcontains $_ })
$linguaggiTesto = ($elenco | ForEach-Object { "``$_``" }) -join " $PUNTO "

# ---------- 5. Scrivo README.md ----------
$oggi = Get-Date
$aggiornato = "$($MESI[$oggi.Month - 1]) $($oggi.Year)"
$modello = [System.IO.File]::ReadAllText((Join-Path $cartella 'README.template.md'), $utf8)
$avviso = "<!-- NON modificare questo file a mano: viene rigenerato da genera-readme.ps1. Modifica progetti.txt (progetti) o README.template.md (testi). -->`n"
$out = $avviso + $modello.Replace('{{IN_ARRIVO}}', $inArrivo).Replace('{{PROGETTI}}', $progetti).Replace('{{LINGUAGGI}}', $linguaggiTesto).Replace('{{AGGIORNATO}}', $aggiornato)
$out = $out.Replace("`r`n", "`n")
[System.IO.File]::WriteAllText((Join-Path $cartella 'README.md'), $out, $utf8)

$tot = @($categorie | ForEach-Object { $_.progetti }).Count
Write-Host "README.md aggiornato: $($categorie.Count) categorie, $tot progetti, $($arrivi.Count) in arrivo."
foreach ($b in $badgeCreati) { Write-Host "Creato il badge $b" }
