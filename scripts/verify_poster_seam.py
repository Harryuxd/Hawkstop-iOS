from PIL import Image
import sys
im=Image.open(sys.argv[1]).convert('RGB'); w,h=im.size
# A fading poster should not return abruptly from the dark background to color
# across most of its width. Ignore the sheet's initial rounded top corners.
x0,x1=int(w*.05),int(w*.95)
score=0;row=0
for y in range(int(h*.20),int(h*.47)):
    near=jump=0
    for x in range(x0,x1):
        a=im.getpixel((x,y-1));b=im.getpixel((x,y))
        if max(abs(a[c]-[10,10,12][c]) for c in range(3))<8:near+=1
        if sum(b)-sum(a)>24:jump+=1
    coverage=min(near,jump)/(x1-x0)
    if coverage>score:score,row=coverage,y
print(f'Max dark-to-color seam coverage: {score:.1%}, row {row}')
assert score<.70, 'Blur spills below the opaque feather edge'
