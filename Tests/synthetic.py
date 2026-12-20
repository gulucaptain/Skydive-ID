import math,random,array
random.seed(16)
a=array.array('f')
for n in range(62):
 f,g=random.choice([(700,1200),(300,2200),(400,900),(500,1650),(560,1900)])
 p=0;z=[0.]*6
 l=random.randrange(1900,4000)
 for j in range(l):
  u=j/l
  p=(p+(122+15*math.sin(n*0.82+u*1.4)+random.gauss(0,1))/16000)%1
  x=float(p<.012)+random.gauss(0,.005)
  for k,fr in enumerate([f+140*u,g+180*u,2650]):
   b=2*k
   x=x+1.92*math.cos(fr*math.pi/8000)*z[b]-.9216*z[b+1]
   z[b+1]=z[b];z[b]=x
  a.append(.003*x*min(1,u*10,(1-u)*5))
 a.extend([0.]*random.randrange(40,1100))
print(len(a),max(a))
a.tofile(open("synthetic.f32","xb"))
