"""Write the video frames the landmarks were picked on into data/.

Needs ffmpeg. f0 to f4 are the helipad frames. lake_clean.png is the frame the lake
landmarks were picked on; lake_damaged.png is the frame at the lake packet's time.
"""
import pathlib
import subprocess

DATA = pathlib.Path(__file__).resolve().parent.parent / 'data'
FRAMES = {'f0': 0.75, 'f1': 87.8, 'f2': 94, 'f3': 100.9, 'f4': 107.2, 'lake_clean': 189.0}


def ffmpeg(*args):
    subprocess.run(['ffmpeg', '-v', 'fatal', '-y', *args], check=True)


def main():
    clip = str(DATA / 'day.mpg')
    for name, seconds in FRAMES.items():
        start = max(seconds - 5, 0)
        ffmpeg('-ss', str(start), '-i', clip, '-ss', str(seconds - start), '-frames:v', '1',
               str(DATA / f'{name}.png'))
    # Decoded from the start of the file, so the damage is the same on every run.
    ffmpeg('-i', clip, '-vf', "select='between(t,186,189.5)'", '-vsync', '0', '-frame_pts', '1',
           str(DATA / 'all%05d.png'))
    (DATA / 'all11286.png').replace(DATA / 'lake_damaged.png')
    for path in DATA.glob('all*.png'):
        path.unlink()


if __name__ == '__main__':
    main()
