import math
atan_values=[]
for i in range (0,12):
    angle=math.atan(math.pow(2,-i))
    angle=math.degrees(angle)
    angle=round(angle*256)
    atan_values.append(angle)
for j in range(0,12):
    print(atan_values[j])
