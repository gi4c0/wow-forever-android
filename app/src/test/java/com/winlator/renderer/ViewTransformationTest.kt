package com.winlator.renderer

import org.junit.Assert.assertArrayEquals
import org.junit.Test

class ViewTransformationTest {
    @Test
    fun `surface matches the game when the shapes match`() {
        assertArrayEquals(intArrayOf(1104, 832), ViewTransformation.unscaledSurfaceSize(2208, 1664, 1104, 832))
    }

    @Test
    fun `surface has no partial bars when the shapes differ by a rounding error`() {
        // Galaxy Z Fold 8, inner display.
        assertArrayEquals(intArrayOf(1104, 834), ViewTransformation.unscaledSurfaceSize(2448, 1848, 1104, 834))
    }

    @Test
    fun `surface keeps the view's shape when the shapes differ`() {
        // A near-square game on a wide cover display: full height at 1:1, bars left and right.
        assertArrayEquals(intArrayOf(1668, 834), ViewTransformation.unscaledSurfaceSize(2400, 1200, 1104, 834))
    }

    @Test
    fun `surface keeps the view's size when the game is larger`() {
        assertArrayEquals(intArrayOf(1280, 720), ViewTransformation.unscaledSurfaceSize(1280, 720, 1920, 1080))
    }
}
