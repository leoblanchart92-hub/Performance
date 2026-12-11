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
  theme:ThemeData(useMaterial3:true,brightness:Brightness.dark,colorScheme:ColorScheme.fromSeed(seedColor:purple,brightness:Brightness.dark),scaffoldBackgroundColor:bg,fontFamily:'Segoe UI',cardTheme:CardThemeData(color:panel,elevation:0,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xFF252D40)))),dividerColor:const Color(0xFF252D40),snackBarTheme:const SnackBarThemeData(behavior:SnackBarBehavior.floating)),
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
 Proc(this.name,this.pid,this.memory,this.cpuTime,{this.cpuPercent=0});
 final String name;
 final int pid;
 final double memory,cpuTime,cpuPercent;
 factory Proc.fromJson(Map<String,dynamic> j)=>Proc(
  j['ProcessName']?.toString()??'Inconnu',
  int.tryParse(j['Id'].toString())??0,
  ((j['WorkingSet64'] as num?)?.toDouble()??0)/1048576,
  (j['CPU'] as num?)?.toDouble()??0,
 );
 Proc withCpuPercent(double value)=>Proc(name,pid,memory,cpuTime,cpuPercent:value);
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
  const script=r"@(Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object ProcessName,Id,CPU,WorkingSet64) | ConvertTo-Json -Compress";
  final r=await Process.run('powershell.exe',['-NoProfile','-NonInteractive','-Command',script]).timeout(const Duration(seconds:20));
  if(r.exitCode!=0)throw Exception('Lecture des processus impossible : ${r.stderr}');
  final output=r.stdout.toString().trim();
  if(output.isEmpty)return <Proc>[];
  final value=jsonDecode(output);
  final list=value is List?value:[value];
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
 Future<void> install(UpdateInfo u,{required void Function(int received,int total) onProgress,required void Function(String status) onStatus})async{
  final client=http.Client();
  final temp=Directory.systemTemp.createTempSync('performance-update-');
  try{
   onStatus('Connexion à GitHub…');
   final request=http.Request('GET',Uri.parse(u.url));
   final response=await client.send(request).timeout(const Duration(seconds:30));
   if(response.statusCode!=200)throw Exception('Téléchargement impossible (HTTP ${response.statusCode}).');
   final total=response.contentLength??0;
   final filename=u.portable?'Performance-Portable.zip':'Performance-Setup-${u.version}.exe';
   final file=File('${temp.path}\\$filename');
   final sink=file.openWrite();
   var received=0;
   try{
    await for(final chunk in response.stream.timeout(const Duration(minutes:2))){
     sink.add(chunk);received+=chunk.length;onProgress(received,total);
    }
   }finally{await sink.close();}
   client.close();
   onStatus('Téléchargement terminé. Préparation de l’installation…');
   if(!u.portable){
    onStatus('Préparation de l’installation et du redémarrage…');
    final appExe=Platform.resolvedExecutable;
    final script=File('\${temp.path}\\install-and-restart.ps1');
    String psQuote(String s)=>"'"+s.replaceAll("'","''")+"'";
    await script.writeAsString('''
\$ErrorActionPreference = 'Stop'
\$installer = \${psQuote(file.path)}
\$app = \${psQuote(appExe)}
try {
  Wait-Process -Id \${pid} -ErrorAction SilentlyContinue
  \$setup = Start-Process -FilePath \$installer -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS' -Verb RunAs -Wait -PassThru
  if (\$setup.ExitCode -ne 0) { throw "Setup exited with code \$([int]\$setup.ExitCode)" }
  if (-not (Test-Path -LiteralPath \$app)) { throw "Application executable not found: \$app" }
  Start-Process -FilePath \$app
} catch {
  \$_.ToString() | Out-File -FilePath (Join-Path \$env:TEMP 'Performance-update-error.log') -Append -Encoding utf8
  if (Test-Path -LiteralPath \$app) { Start-Process -FilePath \$app }
}
''');
    await Process.start('powershell.exe',['-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',script.path],mode:ProcessStartMode.detached);
    exit(0);
   }
   final extract=Directory('${temp.path}\\extracted')..createSync();
   final result=await Process.run('powershell.exe',['-NoProfile','-NonInteractive','-Command','Expand-Archive -LiteralPath "${file.path}" -DestinationPath "${extract.path}" -Force']);
   if(result.exitCode!=0)throw Exception('Extraction de la mise à jour impossible : ${result.stderr}');
   onStatus('Remplacement des fichiers et redémarrage de Performance…');
   final appDir=File(Platform.resolvedExecutable).parent.path;
   final exe=Platform.resolvedExecutable;
   final script=File('${temp.path}\\update.ps1');
   String psQuote(String s)=>"'"+s.replaceAll("'","''")+"'";
   await script.writeAsString('''
\$ErrorActionPreference = 'Stop'
Wait-Process -Id \${pid} -ErrorAction SilentlyContinue
Copy-Item -Path \${psQuote(extract.path+'\\*')} -Destination \${psQuote(appDir)} -Recurse -Force
if (-not (Test-Path -LiteralPath \${psQuote(exe)})) { throw 'Application executable missing after update.' }
Start-Process -FilePath \${psQuote(exe)}
Start-Sleep -Seconds 2
Remove-Item -LiteralPath \${psQuote(temp.path)} -Recurse -Force -ErrorAction SilentlyContinue
''');
   await Process.start('powershell.exe',['-NoProfile','-ExecutionPolicy','Bypass','-File',script.path],mode:ProcessStartMode.detached);
   exit(0);
  }catch(_){client.close();try{if(await temp.exists())await temp.delete(recursive:true);}catch(_){}rethrow;}
 }
}

class HistoryPainter extends CustomPainter{
 HistoryPainter(this.values,this.color);
 final List<double> values;final Color color;
 @override void paint(Canvas canvas,Size size){
  final grid=Paint()..color=const Color(0xFF293145)..strokeWidth=1;
  for(var i=1;i<4;i++){final y=size.height*i/4;canvas.drawLine(Offset(0,y),Offset(size.width,y),grid);}
  if(values.length<2)return;
  final path=Path();
  for(var i=0;i<values.length;i++){
   final x=size.width*i/(values.length-1);
   final y=size.height-(values[i].clamp(0,100)/100)*(size.height-5)-2;
   if(i==0){path.moveTo(x,y);}else{path.lineTo(x,y);}
  }
  final line=Paint()..color=color..style=PaintingStyle.stroke..strokeWidth=2.4..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round;
  canvas.drawPath(path,line);
  final fill=Path.from(path)..lineTo(size.width,size.height)..lineTo(0,size.height)..close();
  canvas.drawPath(fill,Paint()..shader=LinearGradient(colors:[color.withValues(alpha:.25),color.withValues(alpha:.01)],begin:Alignment.topCenter,end:Alignment.bottomCenter).createShader(Offset.zero&size));
 }
 @override bool shouldRepaint(covariant HistoryPainter old)=>old.values!=values||old.color!=color;
}

class HomePage extends StatefulWidget{const HomePage({super.key});@override State<HomePage> createState()=>_HomePageState();}
class _HomePageState extends State<HomePage>{
 final monitor=WinMonitor(),updater=Updater();
 int page=0;
 Snapshot? data;
 List<Proc> procs=[];
 String? error;
 bool updating=false;
 bool processesLoading=false;
 String? processError;
 String processQuery='';
 String processSort='CPU';
 bool processDescending=true;
 final Map<int,double> _previousCpuTimes={};
 DateTime? _lastProcessSample;
 final List<double> cpuHistory=[];
 final List<double> ramHistory=[];
 int updateReceived=0,updateTotal=0;
 String updateStatus='';
 @override void initState(){super.initState();refresh();Future.delayed(const Duration(seconds:3),checkUpdate);}
 Future<void> refresh()async{
  try{final v=await monitor.read();if(!mounted)return;setState((){data=v;error=null;cpuHistory.add(v.cpu);ramHistory.add(v.ram);if(cpuHistory.length>36)cpuHistory.removeAt(0);if(ramHistory.length>36)ramHistory.removeAt(0);});if(page==1)await loadProcesses();}
  catch(e){if(mounted)setState(()=>error=e.toString());}
  if(mounted)Future.delayed(const Duration(seconds:3),refresh);
 }
 Future<void> loadProcesses()async{
  if(processesLoading||!Platform.isWindows)return;
  processesLoading=true;
  try{
   final raw=await monitor.processes();
   final now=DateTime.now();
   final elapsed=_lastProcessSample==null?0.0:now.difference(_lastProcessSample!).inMicroseconds/1000000;
   final cores=Platform.numberOfProcessors;
   final nextCpuTimes=<int,double>{};
   final measured=raw.map((p){
    final previous=_previousCpuTimes[p.pid];
    final percent=previous==null||elapsed<=0?0.0:((p.cpuTime-previous).clamp(0.0,double.infinity)/elapsed/cores*100).clamp(0.0,100.0).toDouble();
    nextCpuTimes[p.pid]=p.cpuTime;
    return p.withCpuPercent(percent);
   }).toList();
   _previousCpuTimes
    ..clear()
    ..addAll(nextCpuTimes);
   _lastProcessSample=now;
   if(mounted)setState((){
    procs=measured;
    processError=null;
   });
  }catch(e){
   if(mounted)setState(()=>processError=e.toString());
  }finally{
   processesLoading=false;
   if(mounted)setState((){});
  }
 }
 Future<void> checkUpdate()async{
  if(updating||!Platform.isWindows)return;
  setState(()=>updating=true);
  try{
   final u=await updater.check();
   if(!mounted)return;
   if(u==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Performance est à jour.')));}
   else{
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
     title:Text('Version ${u.version} disponible'),
     content:const Text('La mise à jour sera téléchargée, installée puis Performance redémarrera automatiquement.'),
     actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Plus tard')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Mettre à jour'))]));
    if(yes==true&&mounted){
     setState((){updateReceived=0;updateTotal=0;updateStatus='Préparation du téléchargement…';});
     StateSetter? refreshDialog;
     showDialog<void>(context:context,barrierDismissible:false,builder:(dialogContext)=>PopScope(canPop:false,child:StatefulBuilder(builder:(context,setDialogState){
      refreshDialog=setDialogState;
      final percent=updateTotal>0?(updateReceived/updateTotal).clamp(0.0,1.0):null;
      final receivedMb=(updateReceived/1048576).toStringAsFixed(1);
      final totalMb=updateTotal>0?(updateTotal/1048576).toStringAsFixed(1):'—';
      return AlertDialog(
       title:const Row(children:[Icon(Icons.system_update_alt_rounded,color:purple),SizedBox(width:10),Text('Mise à jour en cours')]),
       content:SizedBox(width:390,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(updateStatus,style:const TextStyle(fontSize:13)),
        const SizedBox(height:18),
        ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:percent,minHeight:9,backgroundColor:const Color(0xFF293145),color:purple)),
        const SizedBox(height:10),
        Row(children:[Text(updateTotal>0?(percent!*100).toStringAsFixed(0)+'%':'En cours…',style:const TextStyle(fontWeight:FontWeight.bold)),const Spacer(),Text('$receivedMb / $totalMb Mo',style:const TextStyle(color:muted,fontSize:12))]),
        const SizedBox(height:12),
        const Text('Ne fermez pas votre ordinateur. L’application va se fermer puis se relancer avec la nouvelle version.',style:TextStyle(color:muted,fontSize:11))
       ])));
     })));
     await Future.delayed(const Duration(milliseconds:150));
     try{
      await updater.install(u,
       onProgress:(received,total){if(!mounted)return;setState((){updateReceived=received;updateTotal=total;});refreshDialog?.call((){});},
       onStatus:(status){if(!mounted)return;setState(()=>updateStatus=status);refreshDialog?.call((){});});
     }catch(e){
      if(mounted){Navigator.of(context,rootNavigator:true).pop();ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Échec de la mise à jour : $e')));}
     }
    }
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
  if(p.pid==0||p.pid==4||p.pid==pid){
   ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Ce processus système ou Performance ne peut pas être arrêté ici.')));
   return;
  }
  if(!await confirm('Terminer '+p.name,'Fermer le processus PID '+p.pid.toString()+' ? Les données non enregistrées peuvent être perdues.'))return;
  try{
   final r=await Process.run('taskkill.exe',['/PID',p.pid.toString(),'/F']);
   if(r.exitCode!=0){
    final detail=r.stderr.toString().trim().isEmpty?r.stdout.toString().trim():r.stderr.toString().trim();
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(detail.isEmpty?'Windows n’a pas pu arrêter ce processus.':detail)));
   }else if(mounted){
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(p.name+' a été arrêté.')));
   }
  }catch(e){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Impossible d’arrêter le processus : $e')));
  }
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
  return ListView(padding:const EdgeInsets.fromLTRB(30,26,30,34),children:[
   Row(children:[
    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     const Text('Tableau de bord',style:TextStyle(fontSize:29,fontWeight:FontWeight.w800,letterSpacing:-.7)),
     const SizedBox(height:5),const Text('Vue d’ensemble de votre système en temps réel',style:TextStyle(color:muted,fontSize:13))
    ])),
    Container(padding:const EdgeInsets.symmetric(horizontal:13,vertical:9),decoration:BoxDecoration(color:const Color(0xFF142B25),borderRadius:BorderRadius.circular(30),border:Border.all(color:const Color(0xFF245541))),child:const Row(children:[Icon(Icons.circle,size:8,color:Color(0xFF45D69A)),SizedBox(width:8),Text('SURVEILLANCE ACTIVE',style:TextStyle(color:Color(0xFF75E2B2),fontSize:10,fontWeight:FontWeight.bold,letterSpacing:.5))])),
    const SizedBox(width:12),
    IconButton(onPressed:refresh,tooltip:'Actualiser',icon:const Icon(Icons.refresh_rounded))
   ]),
   const SizedBox(height:24),
   if(error!=null)Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xFF33251A),borderRadius:BorderRadius.circular(12)),child:Text('Lecture Windows : $error',style:const TextStyle(color:Colors.orange))),
   if(s==null)const Center(child:Padding(padding:EdgeInsets.all(50),child:CircularProgressIndicator())),
   if(s!=null)...[
    Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF211A39),Color(0xFF171D30),Color(0xFF131A28)],begin:Alignment.topLeft,end:Alignment.bottomRight),borderRadius:BorderRadius.circular(20),border:Border.all(color:const Color(0xFF45356B))),child:Row(children:[
     Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('ÉTAT DE VOTRE PC',style:TextStyle(color:Color(0xFFC1A8FF),fontSize:10,fontWeight:FontWeight.w800,letterSpacing:1.2)),
      const SizedBox(height:9),const Text('Tout est sous contrôle.',style:TextStyle(fontSize:21,fontWeight:FontWeight.w800)),
      const SizedBox(height:5),Text('Votre système est surveillé automatiquement. Dernière mesure à l’instant.',style:TextStyle(color:Colors.white.withValues(alpha:.68),fontSize:12))
     ])),
     Container(width:64,height:64,decoration:BoxDecoration(color:purple.withValues(alpha:.16),shape:BoxShape.circle,border:Border.all(color:purple.withValues(alpha:.45))),child:const Icon(Icons.speed_rounded,color:Color(0xFFC6AEFF),size:32))
    ])),
    const SizedBox(height:19),
    Row(children:[const Text('Performances',style:TextStyle(fontSize:17,fontWeight:FontWeight.w800)),const Spacer(),Text('Actualisation toutes les 3 secondes',style:TextStyle(color:muted,fontSize:10))]),
    const SizedBox(height:12),
    GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,crossAxisSpacing:14,mainAxisSpacing:14,childAspectRatio:2.05,children:[
     metric('PROCESSEUR',s.cpu.toStringAsFixed(0)+'%','Utilisation actuelle',s.cpu,purple,Icons.memory_rounded),
     metric('MÉMOIRE VIVE',s.ram.toStringAsFixed(0)+'%',s.used.toStringAsFixed(0)+' / '+s.total.toStringAsFixed(0)+' Mo utilisés',s.ram,Colors.cyan,Icons.storage_rounded),
     metric('STOCKAGE C:',s.disk.toStringAsFixed(0)+'%',s.diskUsed.toStringAsFixed(1)+' / '+s.diskTotal.toStringAsFixed(1)+' Go utilisés',s.disk,Colors.green,Icons.disc_full_rounded),
     metric('RÉSEAU CUMULÉ','↓ '+s.received.toStringAsFixed(1)+' Mo','↑ '+s.sent.toStringAsFixed(1)+' Mo envoyés',0,Colors.orange,Icons.wifi_rounded)
    ]),
    const SizedBox(height:22),
    Row(children:[
     Expanded(child:chartPanel('Charge processeur',cpuHistory,purple,s.cpu)),
     const SizedBox(width:14),
     Expanded(child:chartPanel('Mémoire vive',ramHistory,Colors.cyan,s.ram))
    ]),
    const SizedBox(height:18),
    Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFF252D40))),child:Row(children:[
     Container(width:42,height:42,decoration:BoxDecoration(color:purple.withValues(alpha:.13),borderRadius:BorderRadius.circular(12)),child:const Icon(Icons.developer_board_rounded,color:purple)),
     const SizedBox(width:13),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Carte graphique',style:TextStyle(color:muted,fontSize:11,fontWeight:FontWeight.bold)),const SizedBox(height:4),Text(s.gpu,style:const TextStyle(fontWeight:FontWeight.w600),maxLines:2,overflow:TextOverflow.ellipsis)])),
     const Text('GPU',style:TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.bold))
    ])),
    const SizedBox(height:12),
    const Text('Les températures et la charge GPU seront affichées lorsqu’une lecture fiable des capteurs sera intégrée. Aucune valeur n’est simulée.',style:TextStyle(color:muted,fontSize:10))
   ]
  ]);
 }
 Widget chartPanel(String title,List<double> values,Color color,double current)=>Container(padding:const EdgeInsets.fromLTRB(16,15,16,12),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFF252D40))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text(title,style:const TextStyle(color:muted,fontSize:11,fontWeight:FontWeight.bold)),
  const SizedBox(height:5),Text(current.toStringAsFixed(0)+'%',style:TextStyle(color:color,fontSize:22,fontWeight:FontWeight.w800)),
  const SizedBox(height:10),SizedBox(height:62,width:double.infinity,child:CustomPaint(painter:HistoryPainter(values,color)))
 ]));
 Widget metric(String title,String value,String detail,double pct,Color color,IconData icon)=>Container(padding:const EdgeInsets.all(17),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFF252D40))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Row(children:[Container(width:31,height:31,decoration:BoxDecoration(color:color.withValues(alpha:.13),borderRadius:BorderRadius.circular(9)),child:Icon(icon,color:color,size:17)),const SizedBox(width:9),Expanded(child:Text(title,style:const TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.w800,letterSpacing:.5),maxLines:1,overflow:TextOverflow.ellipsis))]),
  const Spacer(),Text(value,style:const TextStyle(fontSize:25,fontWeight:FontWeight.w800,letterSpacing:-.5)),Text(detail,style:const TextStyle(color:muted,fontSize:10),maxLines:1,overflow:TextOverflow.ellipsis),
  const SizedBox(height:11),ClipRRect(borderRadius:BorderRadius.circular(9),child:LinearProgressIndicator(value:pct.clamp(0,100)/100,minHeight:5,color:color,backgroundColor:const Color(0xFF252C3B)))
 ]));
 Widget processPage(){
  final query=processQuery.trim().toLowerCase();
  final filtered=procs.where((p)=>p.name.toLowerCase().contains(query)||p.pid.toString().contains(query)).toList();
  filtered.sort((a,b){
   final result=switch(processSort){
    'RAM'=>a.memory.compareTo(b.memory),
    'Nom'=>a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    _=>a.cpuPercent.compareTo(b.cpuPercent),
   };
   return processDescending?-result:result;
  });
  final memoryTotal=procs.fold<double>(0,(sum,p)=>sum+p.memory);
  return Padding(padding:const EdgeInsets.fromLTRB(28,26,28,24),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Row(children:[
    const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text('Gestionnaire de processus',style:TextStyle(fontSize:27,fontWeight:FontWeight.w800)),
     SizedBox(height:4),
     Text('Surveille et gère les applications actives de Windows',style:TextStyle(color:muted,fontSize:12))
    ])),
    IconButton(tooltip:'Actualiser',onPressed:processesLoading?null:loadProcesses,icon:processesLoading?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.refresh_rounded))
   ]),
   const SizedBox(height:18),
   Row(children:[
    Expanded(child:processStat(Icons.apps,'PROCESSUS',procs.length.toString(),'En cours')),
    const SizedBox(width:10),
    Expanded(child:processStat(Icons.memory,'MÉMOIRE',memoryTotal.toStringAsFixed(0)+' Mo','Utilisée par les processus')),
    const SizedBox(width:10),
    Expanded(child:processStat(Icons.speed,'PROCESSEURS',Platform.numberOfProcessors.toString(),'Cœurs logiques'))
   ]),
   const SizedBox(height:16),
   Row(children:[
    Expanded(child:TextField(
     onChanged:(v)=>setState(()=>processQuery=v),
     decoration:InputDecoration(
      hintText:'Rechercher une application ou un PID…',
      prefixIcon:const Icon(Icons.search_rounded),
      filled:true,fillColor:panel,
      contentPadding:const EdgeInsets.symmetric(vertical:13),
      border:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:BorderSide.none),
      suffixIcon:processQuery.isEmpty?null:IconButton(onPressed:()=>setState(()=>processQuery=''),icon:const Icon(Icons.close))
     )
    )),
    const SizedBox(width:10),
    Container(padding:const EdgeInsets.symmetric(horizontal:10),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(12),border:Border.all(color:const Color(0xFF252D40))),child:DropdownButtonHideUnderline(child:DropdownButton<String>(
     value:processSort,
     borderRadius:BorderRadius.circular(12),
     items:const[
      DropdownMenuItem(value:'CPU',child:Text('CPU')),
      DropdownMenuItem(value:'RAM',child:Text('RAM')),
      DropdownMenuItem(value:'Nom',child:Text('Nom')),
     ],
     onChanged:(v){if(v!=null)setState(()=>processSort=v);}
    ))),
    IconButton(tooltip:processDescending?'Ordre décroissant':'Ordre croissant',onPressed:()=>setState(()=>processDescending=!processDescending),icon:Icon(processDescending?Icons.south_rounded:Icons.north_rounded))
   ]),
   const SizedBox(height:12),
   Row(children:[
    const Expanded(child:Text('APPLICATION / PID',style:TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.w800,letterSpacing:.7))),
    SizedBox(width:78,child:Text('CPU',textAlign:TextAlign.right,style:TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.w800))),
    SizedBox(width:90,child:Text('RAM',textAlign:TextAlign.right,style:TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.w800))),
    SizedBox(width:54,child:Text('ACTION',textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:10,fontWeight:FontWeight.w800)))
   ]),
   const SizedBox(height:7),
   if(processError!=null)Container(width:double.infinity,padding:const EdgeInsets.all(12),margin:const EdgeInsets.only(bottom:8),decoration:BoxDecoration(color:const Color(0xFF33251A),borderRadius:BorderRadius.circular(10)),child:Text('Erreur de lecture : $processError',style:const TextStyle(color:Colors.orange,fontSize:11))),
   Expanded(child:Card(child:filtered.isEmpty?Center(child:Text(processesLoading?'Chargement des processus…':processQuery.isNotEmpty?'Aucun résultat pour « $processQuery »':'Aucun processus détecté.',style:const TextStyle(color:muted))):ListView.separated(
    itemCount:filtered.length,
    separatorBuilder:(_,__)=>const Divider(height:1,indent:14,endIndent:14),
    itemBuilder:(context,index){
     final p=filtered[index];
     final protected=p.pid==0||p.pid==4||p.pid==pid;
     return Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:2),child:Row(children:[
      Container(width:34,height:34,margin:const EdgeInsets.only(left:5,right:10),decoration:BoxDecoration(color:purple.withValues(alpha:.12),borderRadius:BorderRadius.circular(9)),child:const Icon(Icons.memory_rounded,color:purple,size:18)),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.center,children:[
       Text(p.name,style:const TextStyle(fontWeight:FontWeight.w600,fontSize:12),maxLines:1,overflow:TextOverflow.ellipsis),
       Text('PID ${p.pid}',style:const TextStyle(color:muted,fontSize:10))
      ])),
      SizedBox(width:78,child:Text(p.cpuPercent.toStringAsFixed(1)+'%',textAlign:TextAlign.right,style:TextStyle(color:p.cpuPercent>=50?Colors.orange:muted,fontSize:12,fontWeight:FontWeight.w600))),
      SizedBox(width:90,child:Text(p.memory.toStringAsFixed(0)+' Mo',textAlign:TextAlign.right,style:const TextStyle(color:muted,fontSize:12))),
      SizedBox(width:54,child:IconButton(
       tooltip:protected?'Processus protégé':'Terminer le processus',
       onPressed:protected?null:()=>stop(p),
       icon:Icon(Icons.stop_circle_outlined,color:protected?muted:Colors.orange,size:20)
      ))
     ]));
    }
   )))
  ]));
 }
 Widget processStat(IconData icon,String label,String value,String detail)=>Container(
  padding:const EdgeInsets.symmetric(horizontal:13,vertical:12),
  decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(13),border:Border.all(color:const Color(0xFF252D40))),
  child:Row(children:[
   Icon(icon,color:purple,size:20),const SizedBox(width:9),
   Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(color:muted,fontSize:9,fontWeight:FontWeight.w800,letterSpacing:.5)),
    const SizedBox(height:3),
    Text(value,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w800)),
    Text(detail,style:const TextStyle(color:muted,fontSize:9),maxLines:1,overflow:TextOverflow.ellipsis)
   ]))
  ])
 );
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
