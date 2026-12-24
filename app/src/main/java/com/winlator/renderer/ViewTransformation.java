package com.winlator.renderer;

public class ViewTransformation {
    public int viewOffsetX;
    public int viewOffsetY;
    public int viewWidth;
    public int viewHeight;
    public float aspect;
    public float sceneScaleX;
    public float sceneScaleY;
    public float sceneOffsetX;
    public float sceneOffsetY;

    /**
     * The surface size, in the outer area's shape, that shows the inner content at its own resolution.
     * Returns the outer size if the content isn't being upscaled.
     */
    public static int[] unscaledSurfaceSize(int outerWidth, int outerHeight, int innerWidth, int innerHeight) {
        float scale = Math.min((float)outerWidth / innerWidth, (float)outerHeight / innerHeight);
        if (scale <= 1) return new int[]{outerWidth, outerHeight};
        // Equal bars on both sides, so the content lands on whole pixels and stays sharp.
        int barX = Math.round((outerWidth / scale - innerWidth) / 2);
        int barY = Math.round((outerHeight / scale - innerHeight) / 2);
        return new int[]{innerWidth + 2 * barX, innerHeight + 2 * barY};
    }

    public void update(int outerWidth, int outerHeight, int innerWidth, int innerHeight) {
        aspect = Math.min((float)outerWidth / innerWidth, (float)outerHeight / innerHeight);
        viewWidth = (int)Math.ceil(innerWidth * aspect);
        viewHeight = (int)Math.ceil(innerHeight * aspect);
        viewOffsetX = (int)((outerWidth - innerWidth * aspect) * 0.5f);
        viewOffsetY = (int)((outerHeight - innerHeight * aspect) * 0.5f);

        sceneScaleX = (innerWidth * aspect) / outerWidth;
        sceneScaleY = (innerHeight * aspect) / outerHeight;
        sceneOffsetX = (innerWidth - innerWidth * sceneScaleX) * 0.5f;
        sceneOffsetY = (innerHeight - innerHeight * sceneScaleY) * 0.5f;
    }
}
