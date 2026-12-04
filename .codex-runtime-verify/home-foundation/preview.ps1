$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$t='.codex-runtime-verify/home-foundation'
$rooms=node -e "const {rooms,living}=require('./.codex-runtime-verify/home-foundation/rooms.cjs');console.log(JSON.stringify([living,...rooms]))" | ConvertFrom-Json
$out=[Drawing.Bitmap]::new(1250,500)
$g=[Drawing.Graphics]::FromImage($out)
$g.InterpolationMode='NearestNeighbor'
$g.PixelOffsetMode='Half'
for($i=0;$i -lt 5;$i++){
 $r=$rooms[$i]
 $file=if($i -eq 0){'Assets/Textures/Environments/Home/Room/Room.png'}else{"$t/art/$($r.background).png"}
 $room=[Drawing.Bitmap]::new((Resolve-Path $file).Path)
 $s=[Drawing.Graphics]::FromImage($room)
 foreach($p in $r.props){$sprite=[Drawing.Bitmap]::new((Resolve-Path "$t/art/$($p[1]).png").Path);$s.DrawImageUnscaled($sprite,$p[2],$p[3]);$sprite.Dispose()}
 $pl=[Drawing.Bitmap]::new((Resolve-Path 'Assets/Sprites/Character/Alex/player.png').Path)
 $s.DrawImage($pl,[Drawing.Rectangle]::new(217,236,64,64),[Drawing.Rectangle]::new(0,0,64,64),[Drawing.GraphicsUnit]::Pixel)
 $s.Dispose();$g.DrawImage($room,[Drawing.Rectangle]::new($i*250,0,250,250));$room.Dispose();$pl.Dispose()
}
$g.Dispose();$out.Save((Join-Path (Resolve-Path $t).Path 'composition.png'));$out.Dispose()

