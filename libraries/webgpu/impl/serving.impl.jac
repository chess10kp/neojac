impl WebScene.serve -> File {
    with self._lock {
        file = self._file;
        if file is None {
            file = File(self.cook(), "application/octet-stream");
            self._file = file;
        }
        return file;
    }
}
