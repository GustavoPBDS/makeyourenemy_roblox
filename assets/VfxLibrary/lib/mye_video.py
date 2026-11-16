"""mye_video: writes preview animations as MP4 (H.264), which opens with a double click on Windows.
Uses Blender's own FFmpeg encoder, so it must run inside Blender (blender --background --python ...).
Animated PNG (mye_draw.write_apng) only plays in a web browser; MP4 plays everywhere.

    import mye_video
    mye_video.write_mp4("out/flight.mp4", frames, fps=24)    # frames: float RGB(A) arrays, same size

Frames are written as temporary PNGs next to the target, then encoded and deleted.
Odd sizes are padded to even (H.264 needs even width and height).
"""
import os
import shutil
import tempfile

import numpy as np


def write_mp4(path, frames, fps=24, quality="HIGH"):
    import bpy

    if not frames:
        raise ValueError("no frames")
    height, width = frames[0].shape[:2]
    even_h, even_w = height + height % 2, width + width % 2
    folder = tempfile.mkdtemp(prefix="mye_video_")
    try:
        names = []
        for index, frame in enumerate(frames):
            rgb = np.clip(frame[..., :3], 0, 1).astype(np.float32)
            if (even_h, even_w) != (height, width):
                padded = np.zeros((even_h, even_w, 3), dtype=np.float32)
                padded[:height, :width] = rgb
                rgb = padded
            image = bpy.data.images.new(f"f{index}", even_w, even_h, alpha=False)
            image.pixels.foreach_set(np.dstack([rgb[::-1], np.ones((even_h, even_w), dtype=np.float32)]).ravel())
            name = f"f{index:04d}.png"
            image.filepath_raw = os.path.join(folder, name)
            image.file_format = "PNG"
            image.save()
            bpy.data.images.remove(image)
            names.append(name)

        scene = bpy.data.scenes.new("mye_video")
        scene.render.resolution_x, scene.render.resolution_y = even_w, even_h
        scene.render.resolution_percentage = 100
        scene.render.fps = fps
        scene.frame_start, scene.frame_end = 1, len(names)
        scene.view_settings.view_transform = "Standard"
        editor = scene.sequence_editor_create()
        strips = editor.strips if hasattr(editor, "strips") else editor.sequences
        strip = strips.new_image("frames", os.path.join(folder, names[0]), channel=1, frame_start=1)
        for name in names[1:]:
            strip.elements.append(name)
        scene.render.use_sequencer = True
        if hasattr(scene.render.image_settings, "media_type"):  # Blender 5: video is its own media type
            scene.render.image_settings.media_type = "VIDEO"
        scene.render.image_settings.file_format = "FFMPEG"
        scene.render.ffmpeg.format = "MPEG4"
        scene.render.ffmpeg.codec = "H264"
        scene.render.ffmpeg.constant_rate_factor = quality
        scene.render.ffmpeg.ffmpeg_preset = "GOOD"
        target = os.path.abspath(path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        scene.render.filepath = target
        window_scene = bpy.context.window.scene if bpy.context.window else None
        with bpy.context.temp_override(scene=scene):
            bpy.ops.render.render(animation=True, scene=scene.name)
        bpy.data.scenes.remove(scene)
        # Blender may append the frame range to the name: normalise to the requested path.
        if not os.path.isfile(target):
            produced = [f for f in os.listdir(os.path.dirname(target)) if f.startswith(os.path.basename(target).replace(".mp4", ""))]
            for name in produced:
                if name.endswith(".mp4") and name != os.path.basename(target):
                    os.replace(os.path.join(os.path.dirname(target), name), target)
                    break
        return target
    finally:
        shutil.rmtree(folder, ignore_errors=True)
