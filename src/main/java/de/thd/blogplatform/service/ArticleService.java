package de.thd.blogplatform.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import de.thd.blogplatform.model.Article;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.*;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

@Service
public class ArticleService {

    private final S3Client s3Client;
    private final ObjectMapper objectMapper;
    
    @Value("${s3.bucket}")
    private String bucketName;

    public ArticleService(S3Client s3Client) {
        this.s3Client = s3Client;
        this.objectMapper = new ObjectMapper();
        this.objectMapper.registerModule(new JavaTimeModule());
    }

    /**
     * Erstellt einen neuen Artikel und speichert ihn in S3
     */
    public Article createArticle(Article article) {
        try {
            // ID und Timestamp generieren (Record ist immutable -> neues Objekt)
            String id = UUID.randomUUID().toString();
            Article created = new Article(id, article.title(), article.author(), Instant.now(), article.body());

            // Artikel als JSON serialisieren
            String articleJson = objectMapper.writeValueAsString(created);

            // In S3 speichern
            String key = "articles/" + created.id() + ".json";
            PutObjectRequest putRequest = PutObjectRequest.builder()
                    .bucket(bucketName)
                    .key(key)
                    .contentType("application/json")
                    .build();

            s3Client.putObject(putRequest, RequestBody.fromString(articleJson));

            return created;
        } catch (Exception e) {
            throw new RuntimeException("Fehler beim Erstellen des Artikels: " + e.getMessage(), e);
        }
    }

    /**
     * Holt alle Artikel aus S3
     */
    public List<Article> getAllArticles() {
        try {
            List<Article> articles = new ArrayList<>();

            // Liste alle Objekte mit Prefix "articles/"
            ListObjectsV2Request listRequest = ListObjectsV2Request.builder()
                    .bucket(bucketName)
                    .prefix("articles/")
                    .build();

            ListObjectsV2Response listResponse = s3Client.listObjectsV2(listRequest);

            // Jeden Artikel laden
            for (S3Object s3Object : listResponse.contents()) {
                String key = s3Object.key();
                if (key.endsWith(".json")) {
                    Article article = getArticleByKey(key);
                    if (article != null) {
                        articles.add(article);
                    }
                }
            }

            return articles;
        } catch (Exception e) {
            throw new RuntimeException("Fehler beim Laden der Artikel: " + e.getMessage(), e);
        }
    }

    /**
     * Holt einen einzelnen Artikel anhand der ID
     */
    public Article getArticleById(String id) {
        String key = "articles/" + id + ".json";
        return getArticleByKey(key);
    }

    /**
     * Hilfsmethode: Lädt Artikel aus S3 anhand des Keys
     */
    private Article getArticleByKey(String key) {
        try {
            GetObjectRequest getRequest = GetObjectRequest.builder()
                    .bucket(bucketName)
                    .key(key)
                    .build();

            String articleJson = s3Client.getObjectAsBytes(getRequest).asUtf8String();
            return objectMapper.readValue(articleJson, Article.class);
        } catch (NoSuchKeyException e) {
            return null;
        } catch (Exception e) {
            throw new RuntimeException("Fehler beim Laden des Artikels: " + e.getMessage(), e);
        }
    }
}
