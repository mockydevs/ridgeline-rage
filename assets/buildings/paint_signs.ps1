# Rasterize lettering locally. Only the finished signs ship with the game.
Add-Type -AssemblyName System.Drawing
$rows = Get-Content "$PSScriptRoot/../../data/names/kisumu_shops.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$rows += [pscustomobject]@{name='MAWIMBI';line='RANGI YA NYUMBA'}
$atlas = [Drawing.Bitmap]::new(4096,2560)
$g = [Drawing.Graphics]::FromImage($atlas)
$g.TextRenderingHint = 'AntiAliasGridFit'
$fmt = [Drawing.StringFormat]::new()
$fmt.Alignment = $fmt.LineAlignment = 'Center'
function Paint-Line($text,$face,$size,$cy,$ink) {
    $font = [Drawing.Font]::new($face,[single]$size,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $w=$g.MeasureString($text,$font).Width
    if($w -gt 965){$font.Dispose();$font=[Drawing.Font]::new($face,[single]($size*965/$w),[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)}
    $g.DrawString($text,$font,$ink,[Drawing.PointF]::new(($x+512),($y+$cy)),$fmt)
    $font.Dispose()
}
for($i=0;$i -lt $rows.Count;$i++){
    $x=1024*($i%4)
    $y=160*[math]::Floor($i/4)
    $style=$i%3
    $bg=[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml(@('#135652','#953924','#174274','#e3b13c','#742439','#375c31','#273941')[$i%7]))
    $g.FillRectangle($bg,$x,$y,1024,160)
    $ink=if($i%7 -eq 3){[Drawing.Brushes]::MidnightBlue}else{[Drawing.Brushes]::FloralWhite}
    $name=$rows[$i].name
    if($style -ne 1){$name=$name.ToUpperInvariant()}
    Paint-Line $name @('Arial Black','Georgia','Trebuchet MS')[$style] 90 55 $ink
    if($style -eq 2){$g.FillRectangle([Drawing.Brushes]::AntiqueWhite,$x,($y+102),1024,58);$ink=[Drawing.Brushes]::MidnightBlue}
    Paint-Line $rows[$i].line 'Arial' 44 128 $ink
    $bg.Dispose()
}
$atlas.Save("$PSScriptRoot/fascia.png",[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$atlas.Dispose()
