"""Compare Flutter shader captures against independent filter definitions."""
import numpy as np
from scipy.special import j1, jn_zeros

a, _, c = jn_zeros(1, 3)

def jinc(x):
    return np.divide(2 * j1(x), x, out=np.ones_like(x), where=(x != 0))

def capture(name, scale):
    return np.fromfile(name + '.rgba', np.uint8).reshape(int(68*scale), int(52*scale), 4)

def cubic(x, B, C):
    inner = (12-9*B-6*C)*x**3 + (-18+12*B+6*C)*x**2 + 6-2*B
    outer = (-B-6*C)*x**3 + (6*B+30*C)*x**2 + (-12*B-48*C)*x + 8*B+24*C
    return np.where(x < 1, inner, np.where(x < 2, outer, 0))/6

y, x = np.indices((68, 52))
original = np.stack([(x*37 + y*63) % 256, np.where(x < 6, 65, 190),
                     135 + 0*x, 255 + 0*x], axis=-1)
for name in ['native', 'restored']:
    np.testing.assert_array_equal(original, capture(name, 1))

cases = [('lanczos', 3, .8, 0), ('unclamped', 3, 0, 0), ('clamped', 3, 1, 0), ('zoom', 2, .8, 0)]
for k in range(6):
    cases.extend([(f'up{k}',2,.8,k),(f'down{k}',.75,.8,k)])
for name, scale, strength, mode in cases:
    width = [0.9812505837223707,1.0164667662867047,1.11,1,1,1][mode]
    if scale < 1:
        width *= (1.15 if mode==1 else 1)/scale
    v, u = (np.indices((int(68*scale), int(52*scale))) + .5) / scale - .5
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    total = np.zeros_like(u)
    sums = np.zeros((*u.shape, 4))
    nearest = []
    for dx in range(-5, 7):
        for dy in range(-5, 7):
            rx, ry = np.abs(i+dx-u)/width, np.abs(j+dy-v)/width
            if mode in (3,4):
                bc=(1/3,1/3) if mode==3 else (0,.5)
                w = cubic(rx,*bc)*cubic(ry,*bc)
            else:
                r = np.hypot(rx, ry)*np.pi
                window = (.5+.5*np.cos(np.pi*r/c)) if mode==2 else jinc(r*a/c)
                w = jinc(r)*window*(r < c)
            color = original[(j+dy).clip(0, 67), (i+dx).clip(0, 51)]
            sums += w[:,:,None] * color
            total += w
            if dx in (0,1) and dy in (0,1):
                nearest.append(color)
    value = sums / total[:,:,None]
    bounded = value.clip(np.min(nearest, axis=0), np.max(nearest, axis=0))
    ref = ((1-strength)*value + strength*bounded).clip(0, 255)
    error = np.abs(capture(name, scale)-ref)
    print(name, 'maximum error', error.max(), 'mean', error.mean())
    assert error.max() < 1.1
for name,scale in [('half',.5),('quarter',.25)]:
    img = capture(name,scale)
    assert img[:,:,0].std()>1 and img[:,:,3].min()==255 and np.all(img[:,:,2]==135)
assert not np.array_equal(capture('system',.75),capture('down1',.75))
