impl demo {
    service = open_service();
    badge = service.subscribe(
        lambda (count: int) { print(f"badge: {count} remaining"); }
    );
    service.subscribe(lambda (count: int) { print(f"log: {count} remaining"); });

    write = service.add("write");
    batch(
        lambda {
            service.add("review");
            service.add("ship");
        },
    );
    badge.dispose();
    write.done = True;
    service.close();
}
