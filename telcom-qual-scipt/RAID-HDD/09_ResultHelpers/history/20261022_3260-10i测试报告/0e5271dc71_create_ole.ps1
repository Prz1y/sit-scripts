$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$dir=Join-Path $root '交付\测试结果附件'
$app=New-Object -ComObject Word.Application
$app.Visible=$false
$app.DisplayAlerts=0
try {
 $doc=$app.Documents.Add()
 foreach($p in Get-ChildItem -LiteralPath $dir -Filter '*.zip' | Sort-Object Name){
  $range=$doc.Range($doc.Content.End-1,$doc.Content.End-1)
  $range.InsertAfter($p.Name+"`r")
  $range=$doc.Range($doc.Content.End-1,$doc.Content.End-1)
  $shape=$doc.InlineShapes.AddOLEObject('Package',$p.FullName,$false,$true,[Type]::Missing,[Type]::Missing,$p.Name,$range)
  $range=$doc.Range($doc.Content.End-1,$doc.Content.End-1)
  $range.InsertAfter("`r")
  Write-Output $p.Name
 }
 $doc.SaveAs2((Join-Path $PSScriptRoot 'attachments.docx'),16)
 $doc.Close(0)
}finally{$app.Quit()}
