using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;

// Offline art assembly. All coordinates refer to source pixels at 1:1 world scale.
class Art {
 static Bitmap atlas, architecture, living, canvas;
 static string folder;
 static Color C(string s){return ColorTranslator.FromHtml("#"+s);}
 static void Box(int x,int y,int w,int h,string color){using(Graphics g=Graphics.FromImage(canvas))using(Brush b=new SolidBrush(C(color)))g.FillRectangle(b,x,y,w,h);}
 static void Frame(int x,int y,int w,int h,string edge,string fill){Box(x,y,w,h,edge);Box(x+2,y+2,w-4,h-4,fill);}
 static int Channel(double a){return Math.Max(0,Math.Min(255,(int)Math.Round(a)));}
 static Color Tone(Color a,bool draft) {
  double lum=.30*a.R+.54*a.G+.16*a.B;
  double mix=draft?.42:.25, gain=draft?.87:.69;
  return Color.FromArgb(255,Channel(15+gain*(mix*a.R+(1-mix)*lum)),Channel(12+gain*(mix*a.G+(1-mix)*lum)),Channel(11+gain*(mix*a.B+(1-mix)*lum)));
 }
 static void Stamp(Bitmap src,int sx,int sy,int sw,int sh,int x,int y,int w,int h){
  for(int j=0;j<h;j++) for(int i=0;i<w;i++){Color a=src.GetPixel(sx+(2*i+1)*sw/(2*w),sy+(2*j+1)*sh/(2*h)); if(a.A>=128)canvas.SetPixel(x+i,y+j,Tone(a,src==architecture));}
 }
 static void Start(int w,int h){canvas=new Bitmap(w,h,PixelFormat.Format32bppArgb);}
 static void Save(string name){canvas.Save(Path.Combine(folder,name+".png"),ImageFormat.Png);canvas.Dispose();}
 static void Wood(int x,int y,int w,int h){ Frame(x,y,w,h,"322c28","484039");Box(x+2,y+2,w-4,2,"5a4d42");Box(x+3,y+h-4,w-6,1,"39312d");}
 static void Rug(int x,int y,int w,int h,string baseCol,string line,string shadow){
  Box(x,y,w,h,shadow);Box(x+2,y+1,w-4,h-2,baseCol);
  for(int k=0;k<2;k++){int d=4+3*k;Box(x+d,y+d,w-2*d,1,line);Box(x+d,y+h-1-d,w-2*d,1,line);Box(x+d,y+d,1,h-2*d,line);Box(x+w-1-d,y+d,1,h-2*d,line);}
  for(int i=5;i<w-5;i+=4){Box(x+i,y-2,1,2,line);Box(x+i,y+h,1,2,line);}
  for(int i=14;i<w-13;i+=14){Box(x+i,y+10,2,1,line);Box(x+i,y+h-11,2,1,line);}
 }
 static void Door(int x){ // Hall: two matching open doorways, with recessed jambs and an ajar leaf.
  Box(x-35,116,70,98,"302b28");Box(x-32,118,64,96,"655749");Box(x-29,122,58,92,"242322");
  Box(x-26,124,52,89,"302d2a");Box(x-23,128,46,83,"38332f");
  for(int i=0;i<13;i++){int off=i/3;Box(x+14+i,124-off,1,87+off,"514238");}
  Box(x+16,160,2,26,"40362f");Box(x+18,170,2,2,"97846b");Box(x-33,211,66,4,"786b58");Box(x-32,215,64,2,"39342e");
 }
 static void BottomDoor(int cx){ // The floor continues through a threshold in the front skirting.
  Box(cx-33,474,66,26,"262322");Box(cx-31,473,62,15,"615548");
  for(int i=0;i<3;i++) Box(cx-30,476+i*5,60,1,"403932");
  Wood(cx-37,473,5,20);Wood(cx+32,473,5,20);
 }
 static void EdgeDoor(bool right,int y){int x=right?479:0;
  // Two end posts flank a walk-through sill. Its boards run into the adjoining room.
  Box(x,y+10,21,63,"63594b");
  for(int j=0;j<6;j++){Box(x,y+13+j*10,21,1,"4a4339");Box(x,y+14+j*10,21,1,"6e6353");}
  for(int j=0;j<2;j++){int yy=y+j*69;Wood(x,yy,21,9);Wood(x+(right?14:0),yy-4,7,15);}
 }
 static void Wallpaper(int mode) {
  string[] walls={"514d43","535350","534b43","474540"};string[] trim={"55493c","565951","554438","4b4036"};
  Box(0,0,500,500,walls[mode]);Box(0,0,500,9,"3c3934");
  for(int y=210;y<480;y++)for(int x=0;x<500;x++){
   Color c=living.GetPixel(x,212+(y-210)%255);
   if(mode==1) {int seam=((x+((y-210)/28%2)*16)%40==0 || (y-210)%28==0)?-9:0;c=Color.FromArgb(85+seam,86+seam,78+seam);}
   else if(mode==2 || mode==3){int row=(y-210)/15; bool seam=(y-210)%15==0 || (x+31*row)%122==0;int v=seam?-9:((row*17)%5); c=Color.FromArgb(84+v,73+v,62+v);}
   canvas.SetPixel(x,y,c);
  }
  if(mode==1 || mode==0){
   int left=mode==0?52:0,right=mode==0?448:500;
   int top=mode==0?130:98;Box(left,top,right-left,195-top,mode==0?"726a58":"696e62");
   for(int y=top;y<195;y+=15){Box(left,y,right-left,1,mode==0?"5b5548":"545a52");for(int x=left+((y-top)/15%2)*15;x<right;x+=30)Box(x,y,1,15,mode==0?"5e574a":"5b6057");}
   Box(left,top-3,right-left,3,trim[mode]);
  } else {
   Box(0,153,500,42,trim[mode]);Box(0,151,500,3,"66584a");Box(0,154,500,2,"35302b");
   for(int x=6;x<500;x+=28){Box(x,157,1,37,"39332e");Box(x+1,157,1,37,"5a4c40");}
  }
  Box(0,195,500,15,"38332e");Box(0,197,500,2,"655749");Box(0,207,500,3,"2f2c29");
  for(int k=0;k<2;k++){int x=k*489;Box(x,210,11,270,"403b33");Box(x+(k==0?8:1),210,2,270,"655b4d");}
  Box(0,480,500,20,"000000");Box(0,479,500,1,"38332d");
 }
 static void Rooms(){
  Start(500,500);Wallpaper(0);EdgeDoor(false,271);Rug(157,274,184,46,"585347","72674f","454037");
  Wood(86,124,92,5);for(int k=0;k<5;k++){int x=90+k*14;Frame(x,112+(k%2)*2,8,11-(k%2)*2,"494238",k%2==0?"81775f":"665f4d");Box(x,111+(k%2)*2,8,2,"524b41");}
  Stamp(architecture,1034,878,121,137,381,109,25,28);Save("Kitchen_Background");
  Start(500,500);Wallpaper(1);BottomDoor(435);Rug(173,297,115,50,"565d53","73776a","474e46");
  Frame(342,100,49,64,"383932","8b9084");Frame(346,104,41,56,"62665c","73786d");
  for(int j=0;j<15;j++)Box(348+j,129-j,2,3,"818579");
  Box(190,151,35,4,"89867a");Box(194,155,24,24,"68665b");Box(196,157,10,19,"848173");Box(210,157,3,18,"777469");Save("Bathroom_Background");
  Start(500,500);Wallpaper(2);BottomDoor(43);Rug(154,300,175,75,"62594c","7b6d58","4b4037");
  Stamp(architecture,1034,878,121,137,226,97,29,33);Save("Alex_Bedroom_Background");
  Start(500,500);Wallpaper(3);Door(45);Door(432);Rug(101,279,301,47,"5b5147","776a57","443c34");
  Stamp(architecture,1034,878,121,137,180,111,20,22);Stamp(architecture,1034,878,121,137,211,106,25,28);
  Save("Upstairs_Hallway_Background");
 }
 static void Props(){
  Start(222,84);Stamp(atlas,65,193,30,42,0,0,60,84);Stamp(atlas,96,193,80,42,60,0,160,84);Save("Kitchen_Counter");
  Start(54,120);Stamp(atlas,34,196,27,60,0,0,54,120);Save("Kitchen_Refrigerator");
  Start(116,64);Stamp(atlas,82,264,42,23,0,0,116,64);Save("Bathroom_Tub");
  Start(30,58);Stamp(atlas,128,257,16,31,0,0,30,58);Save("Bathroom_Toilet");
  Start(44,66);Stamp(atlas,23,258,19,29,0,0,44,66);Save("Bathroom_Basin");
  Start(56,93);Stamp(architecture,993,116,360,602,0,0,56,93);Save("Bedroom_Bookcase");
  Start(43,48);Stamp(architecture,2247,933,220,314,2,2,38,46);Box(13,12,18,3,"655b47");Box(21,5,2,8,"75634c");Box(15,1,14,7,"a29980");Box(13,6,18,3,"92856d");Save("Bedroom_Nightstand");
  Start(121,79);Wood(2,16,115,58);Wood(1,10,6,67);Wood(113,0,7,79);Wood(3,66,110,8);
  Frame(7,14,105,49,"50473e","958975");Box(11,16,98,4,"a29783");Box(8,60,104,5,"766c5c");
  Frame(84,19,24,38,"786e62","a39b88");Box(87,21,16,3,"b3ab96");Box(104,24,2,28,"898171");
  Box(8,14,71,50,"62645a");Box(9,16,62,39,"76786a");Box(9,56,63,7,"676a5e");
  Box(71,13,9,51,"8b8a76");Box(77,14,2,48,"a09c84");for(int j=0;j<5;j++)for(int i=0;i<6;i++)Box(14+i*10+(j%2)*3,20+j*7,2,1,"848575");
  Box(11,62,62,3,"585b51");
  // Turned cover, a seam at the mattress edge, and shallow folds in the pillow.
  Box(9,53,62,2,"808171");Box(10,57,62,1,"707365");
  for(int k=0;k<5;k++){Box(16+k*11,55,2,6-k%3,"616658");Box(18+k*11,56,1,4,"747869");}
  Box(85,19,4,2,"918673");Box(103,19,5,2,"897e6c");Box(85,54,4,3,"897e6c");
  Box(88,23,8,1,"b4aa94");Box(100,49,4,1,"8b8371");Box(98,50,3,1,"928977");
  Box(3,67,108,2,"70604e");Box(113,4,7,3,"7b6851");Box(115,1,3,2,"978468");Save("Bedroom_Bed");
  Start(85,54);Stamp(architecture,2741,1408,468,299,0,0,85,54);Save("Hallway_Console");
  Start(76,76); // Author a CRT on the selected desk, keeping a single replaceable silhouette.
  Stamp(architecture,1755,897,392,351,1,24,74,52);
  Frame(16,3,39,30,"353431","797568");Frame(20,6,30,22,"494a43","343c39");
  Box(23,8,23,2,"4a524a");Box(19,3,33,2,"8d8878");Box(52,9,4,17,"656357");
  Box(43,29,2,1,"9b977b");Box(28,33,14,3,"4e4e45");Box(25,35,21,2,"6c695b");
  Frame(15,38,37,7,"413e37","898476");for(int j=0;j<2;j++)for(int i=0;i<9;i++)Box(18+i*3,40+j*2,2,1,"5b584f");Box(57,40,5,4,"888172");Save("Computer_Desk");
  Start(119,208);Box(3,2,113,203,"34322f");Box(9,3,101,22,"625c50");
  for(int y=23,k=0;y<202;y+=15,k++){Box(8,y,103,10,"625c50");Box(8,y,103,2,"817665");Box(8,y+2,103,1,"6d6558");Box(8,y+10,103,5,"454039");Box(8,y+13,103,2,"36332f");
   Box(8+(k*33)%91,y+2,1,8,"524d44");}
  for(int k=0;k<2;k++){int x=k*109;Wood(x,0,10,205);Box(x+2,1,4,200,"80715c");Wood(x,192,10,16);}
  Save("LivingRoom_Stairs");
  Start(106,51);Box(2,4,102,47,"282725");for(int k=0;k<5;k++){int y=6+8*k;Box(6,y,94,5,k<3?"5b554c":"514b42");Box(6,y,94,1,"776c5e");}Wood(0,2,6,49);Wood(100,2,6,49);Save("Hallway_Stairs");
  Start(500,500);EdgeDoor(true,271);using(Bitmap slice=canvas.Clone(new Rectangle(479,271,21,82),PixelFormat.Format32bppArgb)){slice.Save(Path.Combine(folder,"LivingRoom_Kitchen_Threshold.png"));}canvas.Dispose();
 }
 public static void Main(){folder=".codex-runtime-verify/home-foundation/art";Directory.CreateDirectory(folder);
  string dir="Assets/Textures/Environments/Home/";atlas=new Bitmap(dir+"Tiles/TopDownHouse_FurnitureState2.png");architecture=new Bitmap(dir+"Tiles/HouseTile_Draft.png");living=new Bitmap(dir+"Room/Room.png");Rooms();Props();}
}

