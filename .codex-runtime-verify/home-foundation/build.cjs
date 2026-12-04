const fs=require("fs"), path=require("path"),{rooms,living,routes}=require("./rooms.cjs");
const base=".codex-runtime-verify/home-foundation",env="📁 Environments",world="scenes/Environments/Home",assets="Assets/Textures/Environments/Home";
const final=process.argv.includes("--remove-proxies");
const V=(a)=>"Vector2("+a.join(", ")+")";
function write(file,body){if(fs.existsSync(file)&&fs.readFileSync(file).equals(Buffer.from(body)))return;fs.mkdirSync(path.dirname(file),{recursive:true});fs.writeFileSync(file,body);}
function spritePath(r,key){return assets+"/"+r.folder+"/"+key+".png";}
function promote(r,key){write(spritePath(r,key),fs.readFileSync(base+"/art/"+key+".png"));}
function ext(type,file,id){return '[ext_resource type="'+type+'" path="res://'+file+'" id="'+id+'"]';}
function node(name,type,parent,extra=""){return '[node name="'+name+'"'+(type?' type="'+type+'"':'')+(parent?' parent="'+parent+'"':'')+extra+']';}
function scene(){return {res:[],sub:new Map(),nodes:[]};}
function add(s,head,props=""){s.nodes.push(head+(props?"\n"+props:""));}
function shape(s,w,h){let id="Rect_"+w+"x"+h;if(!s.sub.has(id))s.sub.set(id,'[sub_resource type="RectangleShape2D" id="'+id+'"]\nsize = '+V([w,h]));return 'SubResource("'+id+'")';}
function rect(s,name,parent,x,y,w,h){add(s,node(name,"CollisionShape2D",parent),"position = "+V([x+w/2,y+h/2])+"\nshape = "+shape(s,w,h));}
function sprite(s,name,parent,id,xy,inherited=false){add(s,node(name,"Sprite2D",parent),(inherited?'use_parent_material = true\n':'')+'texture_filter = 1\nposition = '+V(xy)+'\ntexture = ExtResource("'+id+'")\ncentered = false');}
function zoneFile(r){return "resources/Zones/"+r.zone+".tres";}
function sceneFile(r){return world+"/Rooms/"+r.id+".tscn";}
function anchor(s,name,parent,xy,radius,approach,marker){
 add(s,node(name,"",parent,' instance=ExtResource("'+(s===main?'12_interact':'Interact')+'")'),'position = '+V(xy)+'\ninteract_range_world_radius = '+radius+'\nindicator_offset = Vector2(0, -57)');
 let p=parent==="."?name:parent+"/"+name;
 add(s,node(marker,"Marker2D",p),'position = '+V(approach));
}
let main=scene();
main.res.push(ext("Script","scripts/Environments/Home/HomeRoomTraversal.gd","HomeTraversal"));
for(const r of rooms){
 const s=scene();promote(r,r.background);s.res.push(ext("Texture2D",spritePath(r,r.background),"Background"));
 for(const [name,key] of r.props){promote(r,key);s.res.push(ext("Texture2D",spritePath(r,key),name));}
 if(r.id==="AlexBedroom")s.res.push(ext("PackedScene","scenes/Interaction/InteractingComponents.tscn","Interact"));
 add(s,node(r.id,"Node2D",null));sprite(s,"Background",".","Background",[0,0]);
 add(s,node("Bounds","StaticBody2D","."));rect(s,"North","Bounds",-14,192,528,18);
 rect(s,"South","Bounds",-14,480,528,20);rect(s,"West","Bounds",-16,191,28,311);rect(s,"East","Bounds",488,191,28,311);
 for(const [name,key,x,y,solid] of r.props){
  add(s,node(name,solid?"StaticBody2D":"Node2D","."),"position = "+V([x,y]));
  sprite(s,"Artwork",name,name,[0,0]);
  if(solid)rect(s,"Footprint",name,solid[0]-x,solid[1]-y,solid[2],solid[3]);
 }
 if(r.id==="Upstairs"){rect(s,"LeftStairRail","Bounds",6,433,6,47);rect(s,"RightStairRail","Bounds",106,433,6,47);}
 if(r.id==="AlexBedroom")anchor(s,"BedInteraction",".",[438,236],46,[0,34],"Approach");
 write(sceneFile(r),['[gd_scene format=3]',s.res.join('\n'),...s.sub.values(),...s.nodes].join('\n\n')+'\n');
 write(zoneFile(r),'[gd_resource type="Resource" script_class="ZoneDefinition" format=3]\n\n'+ext("Script","scripts/zones/ZoneDefinition.gd","Zone")+'\n\n[resource]\nscript = ExtResource("Zone")\nzone_id = "'+r.zone+'"\ndisplay_name = "'+r.label+'"\ncamera_limit_left = '+r.origin[0]+'\ncamera_limit_top = '+r.origin[1]+'\ncamera_limit_right = '+(r.origin[0]+500)+'\ncamera_limit_bottom = '+(r.origin[1]+500)+'\n');
 main.res.push(ext("PackedScene",sceneFile(r),r.id),ext("Resource",zoneFile(r),r.id+"_zone"));
}
main.res.push(ext("Script","scripts/transitions/ZoneTransition.gd","RoomTransition"));
const lr=env+"/"+living.node;
for(const [name,key,x,y] of living.props){
 promote(living,key);main.res.push(ext("Texture2D",spritePath(living,key),name));
 sprite(main,name,lr+"/Room",name,[x-250,y-250],true);
}
const bounds=lr+"/🧱 RoomBounds";
let source=fs.readFileSync(base+"/home-baseline.txt","utf8").replace(/\r\n/g,"\n");
const realBounds=lr+"/"+source.match(/\[node name="([^"]*RoomBounds)" type="StaticBody2D"/)[1];
rect(main,"StairFlight",realBounds,347,452,119,132);
rect(main,"StairLeftRail",realBounds,347,582,10,22);
rect(main,"StairRightRail",realBounds,456,582,10,22);
rect(main,"DeskFootprint",realBounds,469,453,76,41);
anchor(main,"Computer_Area",lr+"/🚪 Interactions",[496,483],44,[0,28],"Place");
function point(r,xy){return r===living?xy.map((n,i)=>n+r.origin[i]):xy;}
function endpoint(r,n,c,wh,spawn,dest,destRoute){
 let p=env+"/"+r.node;add(main,node(n,"Area2D",p),'position = '+V(point(r,c))+'\ncollision_layer = 0\ncollision_mask = 1\nscript = ExtResource("RoomTransition")\ndestination_zone = ExtResource("'+(dest===living?'9_36xdc':dest.id+'_zone')+'")\ndestination_marker_path = NodePath("../../'+dest.node+'/Arrive_'+destRoute+'")');
 rect(main,"Entrance",p+"/"+n,-wh[0]/2,-wh[1]/2,...wh);add(main,node("Arrive_"+n,"Marker2D",p),'position = '+V(point(r,spawn)));
}
for(const [r,n,c,w,m,d,nn,cc,ww,mm] of routes){endpoint(r,n,c,w,m,d,nn);endpoint(d,nn,cc,ww,mm,r,n);}
for(const r of rooms){
 if(r.id==="AlexBedroom"){const at=source.indexOf('[node name="📍 SpawnPoints"');source=source.slice(0,at)+node(r.node,"",env,' instance=ExtResource("'+r.id+'")')+'\nposition = '+V(r.origin)+'\n\n'+source.slice(at);}
 else {const old=source.split('\n').find(l=>l.startsWith('[node name="'+r.node+'" type="Node2D"'));if(!old)throw Error(r.node);source=source.replace(old,old.replace(' type="Node2D"','').replace(']',' instance=ExtResource("'+r.id+'")]')+'\nposition = '+V(r.origin));}
}
const hazards=["StairFlight","StairLeftRail","StairRightRail","DeskFootprint"].map(n=>realBounds+"/"+n)
 .concat([lr+"/ToUpstairs/Entrance",lr+"/ToKitchen/Entrance"]);
source=source.replace(/(\[node name="[^"]*Home" type="Node2D" unique_id=102146586)\]/,
 '$1 node_paths=PackedStringArray("restored_position_hazards", "safe_living_room_spawn")]\nscript = ExtResource("HomeTraversal")\nrestored_position_hazards = ['+
 hazards.map(p=>'NodePath("'+p+'")').join(", ")+']\nsafe_living_room_spawn = NodePath("'+env+'/📍 SpawnPoints/LivingRoomDoorSpawn")');
if(final){let i=source.indexOf('[node name="PlaceHolders"'),j=source.indexOf('[node name="🍳 Kitchen"',i);if(i<0||j<i)throw Error("Proxies");source=source.slice(0,i)+source.slice(j);let a=source.indexOf('[sub_resource type="CircleShape2D" id="CircleShape2D_g6t7x"]'),b=source.indexOf('[node name=',a);source=source.slice(0,a)+source.slice(b);}
else source=source.replace(/(\[node name="PlaceHolders"[^\n]*\n)/,'$1visible = false\nprocess_mode = 4\n');
source=source.replace('[sub_resource',main.res.join('\n')+'\n\n[sub_resource');
source=source.replace('[node name=',[...main.sub.values()].join('\n\n')+'\n\n[node name=');
write(world+"/home.tscn",source.trimEnd()+'\n\n'+main.nodes.join('\n\n')+'\n');

