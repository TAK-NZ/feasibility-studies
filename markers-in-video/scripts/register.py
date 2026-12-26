"""Carry pixel positions from a clean frame to a damaged frame of the same view.

The video around the lake packet (16:56:35) is damaged below the top 165 rows. The
landmarks are picked on a clean frame (16:56:42) and moved back with a similarity
transform (shift, rotation, scale) fitted on picture features in the intact rows.
Uses the pictures only, not the telemetry.
"""
import pathlib
import cv2
import numpy as np

DATA = pathlib.Path(__file__).resolve().parent.parent / 'data'


def mask(shape, bottom):
    """Picture area without the on-screen text."""
    out = np.zeros(shape, np.uint8)
    out[0:bottom, 160:950] = 255
    out[75:bottom, 950:1280] = 255
    return out


def fit(clean='lake_clean.png', damaged='lake_damaged.png', ratio=0.8):
    a = cv2.imread(str(DATA / clean), cv2.IMREAD_GRAYSCALE)
    b = cv2.imread(str(DATA / damaged), cv2.IMREAD_GRAYSCALE)
    sift = cv2.SIFT_create(contrastThreshold=0.01)
    ka, da = sift.detectAndCompute(a, mask(a.shape, 300))
    kb, db = sift.detectAndCompute(b, mask(b.shape, 165))
    pairs = cv2.BFMatcher().knnMatch(db, da, k=2)
    good = [p for p, q in pairs if p.distance < ratio * q.distance]
    pa = np.float32([ka[m.trainIdx].pt for m in good])
    pb = np.float32([kb[m.queryIdx].pt for m in good])
    cv2.setRNGSeed(0)
    matrix, inliers = cv2.estimateAffinePartial2D(pa, pb, ransacReprojThreshold=3)
    keep = inliers.ravel() == 1
    residual = np.linalg.norm(pa[keep] @ matrix[:, :2].T + matrix[:, 2] - pb[keep], axis=1)
    return matrix, len(good), int(keep.sum()), float(np.median(residual)), pa[keep]


if __name__ == '__main__':
    matrix, matched, kept, residual, points = fit()
    print('matched', matched, 'kept', kept, 'median residual', residual)
    print(matrix)
    print('features span', points.min(0), points.max(0))
    for point in [(581, 334), (471, 448), (517, 399), (596, 214), (985, 364), (1256, 398), (1141, 242)]:
        print(point, np.round(matrix @ [*point, 1]))
