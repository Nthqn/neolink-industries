$token = Read-Host "Jeton API"
$body = @'
{"jsonrpc":"2.0","method":"dashboard.create","id":1,"params":{"name":"NeoLink","display_period":30,"auto_start":1,"pages":[{"widgets":[
{"type":"hostavail","name":"Disponibilite des hotes","x":0,"y":0,"width":36,"height":3,"fields":[{"type":0,"name":"rf_rate","value":"60"}]},
{"type":"problemsbysv","name":"Problemes par gravite","x":36,"y":0,"width":36,"height":3,"fields":[{"type":0,"name":"rf_rate","value":"60"}]},
{"type":"problems","name":"Problemes en cours","x":0,"y":3,"width":72,"height":8,"fields":[{"type":0,"name":"show","value":"3"},{"type":0,"name":"sort_triggers","value":"1"},{"type":0,"name":"severities.0","value":"2"},{"type":0,"name":"severities.1","value":"3"},{"type":0,"name":"severities.2","value":"4"},{"type":0,"name":"severities.3","value":"5"}]},
{"type":"svggraph","name":"Processeur des DC","x":0,"y":11,"width":36,"height":6,"fields":[{"type":1,"name":"ds.0.hosts.0","value":"SRV-DC-*"},{"type":1,"name":"ds.0.items.0","value":"CPU utilization"}]},
{"type":"svggraph","name":"Memoire des serveurs","x":36,"y":11,"width":36,"height":6,"fields":[{"type":1,"name":"ds.0.hosts.0","value":"SRV-*"},{"type":1,"name":"ds.0.items.0","value":"Memory utilization"}]}
]}]}}
'@
Invoke-RestMethod -Uri "https://zabbix.neolink.internal/api_jsonrpc.php" -Method Post -ContentType "application/json" -Headers @{Authorization="Bearer $token"} -Body $body | ConvertTo-Json -Depth 5
