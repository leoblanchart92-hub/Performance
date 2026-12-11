import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

const purple=Color(0xFF9B6DFF), bg=Color(0xFF090B12), panel=Color(0xFF141927), muted=Color(0xFF8993AA);
const repository='leoblanchart92-hub/Performance';

void main()=>runApp(const PerformanceApp());
class PerformanceApp extends StatelessWidget{
 const PerformanceApp({super.key});
 @override Widget build(BuildContext context)=>MaterialApp(
  title:'Performance',debugShowCheckedModeBanner:false,
  theme:ThemeData(useMaterial3:true,brightness:Brightness.dark,colorScheme:ColorScheme.fromSeed(seedColor:purple,brightness:Brightness.dark),scaffoldBackgroundColor:bg,fontFamily:'Segoe UI'),
  home:const HomePage());
}

class Snapshot{
 Snapshot(this.cpu,this.ram,this.used,this.total,this.disk,this.diskUsed,this.diskTotal,this.gpu,this.sent,this.received);
 final double cpu,ram,used,total,disk,diskUsed,diskTotal,sent,received; final String gpu;
 factory Snapshot.fromJson(Map<String,dynamic> j){
  double n(String k)=>(j[k] as num?)?.toDouble()??0;
  return Snapshot(n('cpu'),n('ram'),n('ramUsed'),n('ramTotal'),n('disk'),n('diskUsed'),n('diskTotal'),j['gpu']?.toString()??'Non détecté',n('sent'),n('received'));
 }
}
class Proc{
 Proc(this.name,this.pid,this.memory,this.cpu);
 final String name;final int pid;final double memory,cpu;
 factory Proc.fromJson(Map<String,dynamic> j)=>Proc(j['ProcessName']?.toString()??'Inconnu',int.tryParse(j['Id'].toString())??0,((j['WorkingSet64'] as num?)?.toDouble()??0)/1048576,(j['CPU'] as num?)?.toDouble()??0);
}
class WinMonitor{
 static const ps=r'''
$ErrorActionPreference='Stop'
$cpu=(Get-CimInstance Win32_Processor|Measure-Object LoadPercentage -Average).Average
$os=Get-CimInstance Win32_OperatingSystem
$total=[double]$os.TotalVisibleMemorySize/1024
$free=[double]$os.FreePhysicalMemory/1024
$d=Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
$gpu=Get-CimInstance Win32_VideoController|Select-Object -First 1 -ExpandProperty Name
$sent=(Get-NetAdapterStatistics -ErrorAction SilentlyContinue|Measure-Object SentBytes -Sum).Sum
$received=(Get-NetAdapterStatistics -ErrorAction SilentlyContinue|Measure-Object ReceivedBytes -Sum).Sum
@{cpu=[math]::Round([double]$cpu,1);ram=[math]::Round((($total-$free)/$total)*100,1);ramUsed=[math]::Round($total-$free,0);ramTotal=[math]::Round($total,0);disk=if($d.Size -gt 0){[math]::Round((($d.Size-$d.FreeSpace)/$d.Size)*100,1)}else{0};diskUsed=[math]::Round(([double]$d.Size-[double]$d.FreeSpace)/1GB,1);diskTotal=[math]::Round([double]$d.Size/1GB,1);gpu=[string]$gpu;sent=[math]::Round([double]$sent/1MB,1);received=[math]::Round([double]$received/1MB,1)}|ConvertTo-Json -Compress
''';
 Future<Snapshot> read()async{
  if(!Platform.isWindows)throw UnsupportedError('Windows 10/11 requis.');
  final r=await Process.run('powershell.exe',['-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-Command',ps]).timeout(const Duration(seconds:15));
  if(r.exitCode!=0)throw Exception(r.stderr.toString());
  return Snapshot.fromJson(jsonDecode(r.stdout.toString()) as Map<String,dynamic>);
 }
 Future<List<Proc>> processes()async{
  const script=r'Get-Process|Sort-Object WorkingSet64 -Descending|Select-Object -First 100 ProcessName,Id,CPU,WorkingSet64|ConvertTo-Json -Compress';
  final r=await Process.run('powershell.exe',['-NoProfile','-NonInteractive','-Command',script]);
  if(r.exitCode!=0)throw Exception('Lecture des processus impossible.');
  final value=jsonDecode(r.stdout.toString());final list=value is List?value:[value];
  return list.whereType<Map<String,dynamic>>().map(Proc.fromJson).toList();
 }
}
class UpdateInfo{UpdateInfo(this.version,this.url,this.portable);final String version,url;final bool portable;}
class Updater{
 bool get isPortable{
  final exe=Platform.resolvedExecutable.toLowerCase();
  final roots=[Platform.environment['ProgramFiles'],Platform.environment['ProgramFiles(x86)']].whereType<String>().map((p)=>p.toLowerCase());
  return !roots.any((p)=>exe.startsWith(p+'\\'));
 }
 Future<UpdateInfo?> check()async{
  final current=(await PackageInfo.fromPlatform()).version;
  final r=await http.get(Uri.parse('https://api.github.com/repos/'+repository+'/releases/latest'),headers:{'Accept':'application/vnd.github+json','User-Agent':'Performance-Desktop'}).timeout(const Duration(seconds:15));
  if(r.statusCode==404)return null;if(r.statusCode!=200)throw Exception('GitHub HTTP '+r.statusCode.toString());
  final release=jsonDecode(r.body) as Map<String,dynamic>;
  final version=(release['tag_name']??'').toString().replaceFirst(RegExp(r'^v'),'');
  if(version.isEmpty||!newer(version,current))return null;
  final wanted=isPortable?'Performance-Portable.zip':'Performance-Setup.exe';
  final assets=(release['assets'] as List? ?? []);Map<String,dynamic>? asset;
  for(final a in assets){if(a is Map<String,dynamic>&&a['name']==wanted)asset=a;}
  if(asset==null)throw Exception('Fichier de mise à jour absent : '+wanted);
  return UpdateInfo(version,asset['browser_download_url'].toString(),isPortable);
 }
 bool newer(String a,String b){
  List<int> parts(String s)=>s.split('+').first.split('.').map((x)=>int.tryParse(x)??0).toList();
  final x=parts(a),y=parts(b);
  for(var i=0;i<(x.length>y.length?x.length:y.length);i++){final l=i<x.length?x[i]:0,r=i<y.length?y[i]:0;if(l!=r)return l>r;}
  return false;
 }
 Future<void> install(UpdateInfo u)async{
  final r=await http.get(Uri.parse(u.url)).timeout(const Duration(minutes:5));
  if(r.statusCode!=200)throw Exception('Téléchargement impossible.');
  if(!u.portable){
   final f=File(Directory.systemTemp.path+Platform.pathSeparator+'Performance-Setup-'+u.version+'.exe');
   await f.writeAsBytes(r.bodyBytes,flush:true);
   await Process.start(f.path,['/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART'],mode:ProcessStartMode.detached);
   exit(0);
  }
  final temp=Directory.systemTemp.createTempSync('performance-update-');
  final zip=File('${temp.path}\\Performance-Portable.zip');
  await zip.writeAsBytes(r.bodyBytes,flush:true);
  final extract=Directory('${temp.path}\\extracted')..createSync();
  final result=await Process.run('powershell.exe',['-NoProfile','-NonInteractive','-Command','Expand-Archive -LiteralPath "${zip.path}" -DestinationPath "${extract.path}" -Force']);
  if(result.exitCode!=0)throw Exception('Extraction de la mise à jour impossible : ${result.stderr}');
  final appDir=File(Platform.resolvedExecutable).parent.path;
  final exe=Platform.resolvedExecutable;
  final script=File('${temp.path}\\update.ps1');
  String psQuote(String s)=>"'"+s.replaceAll("'","''")+"'";
  await script.writeAsString('''
\$ErrorActionPreference = 'Stop'
Wait-Process -Id ${pid} -ErrorAction SilentlyContinue
Copy-Item -Path ${psQuote(extract.path+'\\*')} -Destination ${psQuote(appDir)} -Recurse -Force
Start-Process -FilePath ${psQuote(exe)}
Remove-Item -LiteralPath ${psQuote(temp.path)} -Recurse -Force -ErrorAction SilentlyContinue
''');
  await Process.start('powershell.exe',['-NoProfile','-ExecutionPolicy','Bypass','-File',script.path],mode:ProcessStartMode.detached);
  exit(0);
 }
}

class HomePage extends StatefulWidget{const HomePage({super.key});@override State<HomePage> createState()=>_HomePageState();}
class _HomePageState extends State<HomePage>{
 final monitor=WinMonitor(),updater=Updater();int page=0;Snapshot? data;List<Proc> procs=[];String? error;bool updating=false;
 @override void initState(){super.initState();refresh();Future.delayed(const Duration(seconds:3),checkUpdate);}
 Future<void> refresh()async{
  try{final v=await monitor.read();if(!mounted)return;setState((){data=v;error=null;});if(page==1)await loadProcesses();}
  catch(e){if(mounted)setState(()=>error=e.toString());}
  if(mounted)Future.delayed(const Duration(seconds:3),refresh);
 }
 Future<void> loadProcesses()async{try{final p=await monitor.processes();if(mounted)setState(()=>procs=p);}catch(_){}}
 Future<void> checkUpdate()async{
  if(updating||!Platform.isWindows)return;setState(()=>updating=true);
  try{
   final u=await updater.check();
   if(!mounted)return;
   if(u==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Performance est à jour.')));}
   else{
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text('Version '+u.version+' disponible'),content:const Text('Télécharger et installer la mise à jour ? Performance va se fermer pendant l’installation.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Plus tard')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Mettre à jour'))]));
    if(yes==true)await updater.install(u);
   }
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Mise à jour : '+e.toString())));}
  finally{if(mounted)setState(()=>updating=false);}
 }
 Future<bool> confirm(String title,String message)async=>await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(title),content:Text(message),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Annuler')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirmer'))]))??false;
 Future<void> cleanTemp()async{
  if(!await confirm('Nettoyage temporaire','Supprimer les éléments accessibles dans le dossier temporaire du compte ? Les fichiers verrouillés seront ignorés.'))return;
  var count=0;final cutoff=DateTime.now().subtract(const Duration(days:1));await for(final e in Directory.systemTemp.list(followLinks:false)){try{if(e is File && (await e.stat()).modified.isBefore(cutoff)){await e.delete();count++;}}on FileSystemException{}}
  if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(count.toString()+' éléments supprimés.')));
 }
 Future<void> highPerf()async{
  if(!await confirm('Hautes performances','Activer le profil Windows Hautes performances ? La consommation et la température peuvent augmenter.'))return;
  final r=await Process.run('powercfg.exe',['/setactive','SCHEME_MAX']);
  if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(r.exitCode==0?'Profil activé.':'Windows n’a pas pu activer ce profil.')));
 }
 Future<void> stop(Proc p)async{
  if(!await confirm('Terminer '+p.name,'Forcer la fermeture du processus PID '+p.pid.toString()+' ? Les données non enregistrées peuvent être perdues.'))return;
  final r=await Process.run('taskkill.exe',['/PID',p.pid.toString(),'/T','/F']);
  if(r.exitCode!=0&&mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(r.stderr.toString())));
  await loadProcesses();
 }
 @override Widget build(BuildContext context)=>Scaffold(body:Row(children:[
  NavigationRail(extended:true,backgroundColor:const Color(0xFF0D111B),selectedIndex:page,onDestinationSelected:(i){setState(() { page=i; });if(i==1)loadProcesses();},
   leading:const Padding(padding:EdgeInsets.fromLTRB(12,24,12,32),child:Row(children:[CircleAvatar(backgroundColor:purple,child:Text('P')),SizedBox(width:10),Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('PERFORMANCE',style:TextStyle(fontWeight:FontWeight.w900)),Text('PC CONTROL CENTER',style:TextStyle(color:muted,fontSize:9))])])),
   destinations:const[NavigationRailDestination(icon:Icon(Icons.space_dashboard_outlined),selectedIcon:Icon(Icons.space_dashboard),label:Text('Vue générale')),NavigationRailDestination(icon:Icon(Icons.memory_outlined),selectedIcon:Icon(Icons.memory),label:Text('Processus')),NavigationRailDestination(icon:Icon(Icons.bolt_outlined),selectedIcon:Icon(Icons.bolt),label:Text('Optimisation'))],
   trailing:Expanded(child:Align(alignment:Alignment.bottomLeft,child:TextButton.icon(onPressed:updating?null:checkUpdate,icon:updating?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.system_update),label:const Text('Rechercher une mise à jour'))))),
  const VerticalDivider(width:1),Expanded(child:page==0?dashboard():page==1?processPage():optimizerPage())
 ]));
 Widget dashboard(){
  final s=data;
  return ListView(padding:const EdgeInsets.all(28),children:[
   const Text('Vue générale',style:TextStyle(fontSize:28,fontWeight:FontWeight.w800)),const Text('Surveillance en direct de votre machine',style:TextStyle(color:muted)),const SizedBox(height:24),
   if(error!=null)Text('Lecture Windows : '+error!,style:const TextStyle(color:Colors.orange)),
   if(s==null)const Center(child:Padding(padding:EdgeInsets.all(40),child:CircularProgressIndicator())),
   if(s!=null)...[
    GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,crossAxisSpacing:16,mainAxisSpacing:16,childAspectRatio:2.1,children:[
     metric('PROCESSEUR',s.cpu.toStringAsFixed(0)+'%','Charge CPU',s.cpu,purple,Icons.memory),
     metric('MÉMOIRE VIVE',s.ram.toStringAsFixed(0)+'%',s.used.toStringAsFixed(0)+' / '+s.total.toStringAsFixed(0)+' Mo',s.ram,Colors.cyan,Icons.storage),
     metric('STOCKAGE C:',s.disk.toStringAsFixed(0)+'%',s.diskUsed.toStringAsFixed(1)+' / '+s.diskTotal.toStringAsFixed(1)+' Go',s.disk,Colors.green,Icons.disc_full),
     metric('RÉSEAU CUMULÉ','↓ '+s.received.toStringAsFixed(1)+' Mo','↑ '+s.sent.toStringAsFixed(1)+' Mo envoyés',0,Colors.orange,Icons.wifi)]),
    const SizedBox(height:16),panelBox(Row(children:[const Icon(Icons.developer_board,color:purple,size:26),const SizedBox(width:12),const Text('CARTE GRAPHIQUE',style:TextStyle(color:muted,fontSize:11,fontWeight:FontWeight.bold)),const Spacer(),Flexible(child:Text(s.gpu,textAlign:TextAlign.end))])),
    const SizedBox(height:12),const Text('La charge GPU et les températures nécessitent une intégration spécifique aux pilotes ; elles ne sont pas simulées.',style:TextStyle(color:muted,fontSize:11))
   ]
  ]);
 }
 Widget metric(String title,String value,String detail,double pct,Color color,IconData icon)=>panelBox(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Row(children:[Icon(icon,color:color,size:18),const SizedBox(width:8),Text(title,style:const TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.bold))]),
  const Spacer(),Text(value,style:const TextStyle(fontSize:27,fontWeight:FontWeight.w800)),Text(detail,style:const TextStyle(color:muted,fontSize:11),maxLines:1,overflow:TextOverflow.ellipsis),
  const SizedBox(height:10),ClipRRect(borderRadius:BorderRadius.circular(9),child:LinearProgressIndicator(value:pct.clamp(0,100)/100,minHeight:5,color:color,backgroundColor:const Color(0xFF252C3B)))
 ]));
 Widget processPage()=>Padding(padding:const EdgeInsets.all(28),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  const Text('Processus',style:TextStyle(fontSize:28,fontWeight:FontWeight.w800)),const Text('Applications et processus Windows actifs',style:TextStyle(color:muted)),
  Align(alignment:Alignment.centerRight,child:IconButton(onPressed:loadProcesses,icon:const Icon(Icons.refresh))),
  Expanded(child:Card(child:ListView.separated(itemCount:procs.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(c,i){
   final p=procs[i];return ListTile(leading:const Icon(Icons.memory,color:purple),title:Text(p.name),subtitle:Text('PID '+p.pid.toString()+' · CPU '+p.cpu.toStringAsFixed(1)+' s'),trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text(p.memory.toStringAsFixed(0)+' Mo',style:const TextStyle(color:muted)),IconButton(onPressed:()=>stop(p),icon:const Icon(Icons.stop_circle_outlined,color:Colors.orange))]));
  })))
 ]));
 Widget optimizerPage()=>ListView(padding:const EdgeInsets.all(28),children:[
  const Text('Optimisation',style:TextStyle(fontSize:28,fontWeight:FontWeight.w800)),const Text('Chaque action nécessite votre confirmation.',style:TextStyle(color:muted)),const SizedBox(height:22),
  action(Icons.cleaning_services,'Fichiers temporaires','Nettoyer le dossier temporaire du compte.','Nettoyer',cleanTemp),
  action(Icons.rocket_launch,'Applications au démarrage','Ouvrir les paramètres Windows de démarrage.','Ouvrir',()async{await Process.run('cmd.exe',['/c','start','','ms-settings:startupapps']);}),
  action(Icons.speed,'Hautes performances','Activer le profil Windows Hautes performances.','Activer',highPerf)
 ]);
 Widget action(IconData icon,String title,String desc,String label,Future<void> Function() callback)=>Padding(padding:const EdgeInsets.only(bottom:14),child:panelBox(Row(children:[
  Icon(icon,color:purple,size:26),const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),Text(desc,style:const TextStyle(color:muted,fontSize:11))])),
  FilledButton(onPressed:callback,child:Text(label))
 ])));
 Widget panelBox(Widget child)=>Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(14),border:Border.all(color:const Color(0xFF252C3B))),child:child);
}
