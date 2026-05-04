package de.thd.blogplatform.model;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.Instant;

public record Article(
        String id,
        String title,
        String author,
        @JsonFormat(shape = JsonFormat.Shape.STRING, pattern = "yyyy-MM-dd'T'HH:mm:ss'Z'", timezone = "UTC")
        Instant createdAt,
        String body
) {}
