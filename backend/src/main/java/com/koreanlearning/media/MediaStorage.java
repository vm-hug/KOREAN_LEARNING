package com.koreanlearning.media;

import java.io.IOException;
import java.io.InputStream;

interface MediaStorage {

    Upload upload(MediaAsset asset, InputStream input) throws IOException;

    byte[] read(MediaAsset asset) throws IOException;

    void delete(MediaAsset asset) throws IOException;

    record Upload(String assetId, String format, long size) {}
}
