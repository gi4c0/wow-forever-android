package com.winlator.xserver.requests;

import static com.winlator.xserver.Keyboard.KEYSYMS_PER_KEYCODE;
import static com.winlator.xserver.XClientRequestHandler.RESPONSE_CODE_SUCCESS;

import com.winlator.xconnector.XInputStream;
import com.winlator.xconnector.XOutputStream;
import com.winlator.xconnector.XStreamLock;
import com.winlator.xserver.Keyboard;
import com.winlator.xserver.XClient;
import com.winlator.xserver.XKeycode;
import com.winlator.xserver.errors.XRequestError;

import java.io.IOException;

public abstract class KeyboardRequests {
    /**
     * Keycodes of each modifier (Shift, Lock, Control, Mod1..Mod5), two per modifier, 0 for none.
     * Matches the state bits Keyboard.getModifierFlag sets. Wine finds its Num Lock mask here.
     */
    private static final byte[][] MODIFIER_KEYCODES = {
            {XKeycode.KEY_SHIFT_L.getId(), XKeycode.KEY_SHIFT_R.getId()},
            {XKeycode.KEY_CAPS_LOCK.getId(), 0},
            {XKeycode.KEY_CTRL_L.getId(), XKeycode.KEY_CTRL_R.getId()},
            {XKeycode.KEY_ALT_L.getId(), XKeycode.KEY_ALT_R.getId()},
            {XKeycode.KEY_NUM_LOCK.getId(), 0},
            {0, 0},
            {0, 0},
            {0, 0},
    };

    public static void getKeyboardMapping(XClient client, XInputStream inputStream, XOutputStream outputStream) throws IOException, XRequestError {
        byte firstKeycode = inputStream.readByte();
        int count = inputStream.readUnsignedByte();
        inputStream.skip(2);

        try (XStreamLock lock = outputStream.lock()) {
            outputStream.writeByte(RESPONSE_CODE_SUCCESS);
            outputStream.writeByte(KEYSYMS_PER_KEYCODE);
            outputStream.writeShort(client.getSequenceNumber());
            outputStream.writeInt(count);
            outputStream.writePad(24);

            int i = firstKeycode - Keyboard.MIN_KEYCODE;
            while (count != 0) {
                outputStream.writeInt(client.xServer.keyboard.keysyms[i]);
                count--;
                i++;
            }
        }
    }

    public static void getModifierMapping(XClient client, XInputStream inputStream, XOutputStream outputStream) throws IOException, XRequestError {
        try (XStreamLock lock = outputStream.lock()) {
            outputStream.writeByte(RESPONSE_CODE_SUCCESS);
            outputStream.writeByte((byte)MODIFIER_KEYCODES[0].length);
            outputStream.writeShort(client.getSequenceNumber());
            outputStream.writeInt(MODIFIER_KEYCODES.length * MODIFIER_KEYCODES[0].length / 4);
            outputStream.writePad(24);
            for (byte[] keycodes : MODIFIER_KEYCODES) {
                for (byte keycode : keycodes) outputStream.writeByte(keycode);
            }
        }
    }
}