package cl.duoc.notificationservice.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.sqs.SqsAsyncClient;
import software.amazon.awssdk.services.sqs.SqsAsyncClientBuilder;

import java.net.URI;

/**
 * Cliente SQS único para la aplicación.
 *
 * <p>En local apunta a LocalStack (AWS_SQS_ENDPOINT=http://localstack:4566) y
 * usa credenciales de prueba. En AWS el endpoint queda vacío y el SDK usa la
 * cadena de credenciales por defecto, es decir, el rol IAM de la instancia EC2.
 * Así la misma imagen funciona en ambos entornos sin recompilar.</p>
 */
@Configuration
public class SqsConfig {

    @Value("${aws.sqs.endpoint:}")
    private String endpoint;

    @Value("${aws.sqs.region:us-east-1}")
    private String region;

    @Bean
    public SqsAsyncClient sqsAsyncClient() {
        SqsAsyncClientBuilder builder = SqsAsyncClient.builder()
                .region(Region.of(region));

        if (endpoint != null && !endpoint.isBlank()) {
            builder.endpointOverride(URI.create(endpoint))
                    .credentialsProvider(StaticCredentialsProvider.create(
                            AwsBasicCredentials.create("test", "test")));
        }

        return builder.build();
    }
}
