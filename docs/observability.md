# 📈 Observability

Open Grafana, and choose **Explore**: `Prometheus` has the metrics, `Loki` the logs. The dashboards of the
cluster are under **Dashboards**.

## Logs

Write to the standard output, and Alloy sends it to Loki: no logging library has to know about Loki. Every line has
the labels `namespace`, `pod`, `container`, and `app` (the label `app.kubernetes.io/name` of the pod).

In .NET, JSON lines are the most useful, because their fields can be queried:

```csharp
builder.Logging.AddJsonConsole();
```

```csharp
logger.LogInformation("Updated {TotalUpdated} sessions", count);
```

| Question | LogQL |
| --- | --- |
| Every line of an application | `{app="whoami"}` |
| Only the errors | `{app="myapp"} \| json \| LogLevel="Error"` |
| Lines per second, by pod | `sum by (pod) (rate({app="myapp"}[5m]))` |
| Average of a logged number | `avg_over_time({app="myapp"} \| json \| unwrap State_TotalUpdated [1h])` |

## Metrics

Expose them with OpenTelemetry (packages `OpenTelemetry.Extensions.Hosting`, `OpenTelemetry.Instrumentation.AspNetCore`,
and the prerelease `OpenTelemetry.Exporter.Prometheus.AspNetCore`):

```csharp
builder.Services.AddOpenTelemetry().WithMetrics(metrics => metrics
    .AddAspNetCoreInstrumentation()
    .AddMeter("MyApp")
    .AddPrometheusExporter());

app.MapPrometheusScrapingEndpoint(); // /metrics
```

Then tell Prometheus to collect them. The labels are the ones of your service, the port is its name:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: myapp
  namespace: myapp
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: myapp
  endpoints:
    - port: http
      path: /metrics
```

The service needs the label, too (`metadata.labels`), not only the pods. The path `/metrics` is public if the
`HTTPRoute` sends everything to the application: serve it on another port if that is a problem.

| Question | PromQL |
| --- | --- |
| Requests per second | `sum(rate(http_server_request_duration_seconds_count[5m]))` |
| 95% of the requests are faster than | `histogram_quantile(0.95, sum by (le) (rate(http_server_request_duration_seconds_bucket[5m])))` |
| Memory of the pods | `sum by (pod) (container_memory_working_set_bytes{namespace="myapp", container!=""})` |
| Containers that restarted today | `increase(kube_pod_container_status_restarts_total[1d]) > 0` |

A dashboard variable that lists the pods: `label_values(kube_pod_info{namespace="myapp"}, pod)`.

## Alerts

Alertmanager is turned off, because without a receiver nobody sees its messages. Turn it on, with a receiver, in
[`charts/kube-prometheus-stack/values.yaml`](../charts/kube-prometheus-stack/values.yaml).
