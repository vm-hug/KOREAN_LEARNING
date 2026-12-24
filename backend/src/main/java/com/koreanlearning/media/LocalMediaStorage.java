package com.koreanlearning.media;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;

final class LocalMediaStorage implements MediaStorage {

    private final Path directory;

    LocalMediaStorage(Path directory) {
        this.directory = directory;
    }

    @Override
    public Upload upload(MediaAsset asset, InputStream input) throws IOException {
        Files.createDirectories(directory);
        long length = Files.copy(input, path(asset), StandardCopyOption.REPLACE_EXISTING);
        return new Upload(null, asset.format(), length);
    }

    @Override
    public byte[] read(MediaAsset asset) throws IOException {
        return Files.readAllBytes(path(asset));
    }

    @Override
    public void delete(MediaAsset asset) throws IOException {
        Files.deleteIfExists(path(asset));
    }

    private Path path(MediaAsset asset) {
        return directory.resolve(asset.id().toString());
    }
}
