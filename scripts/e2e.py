#!/usr/bin/env python3
"""
Prueba end-to-end del flujo principal de RecetaYA.

Uso:
    python3 scripts/e2e.py [API_BASE]

Por defecto usa http://localhost:8080/api y la contraseña seed "secret123-dev".
En CI se pasa la URL pública del gateway y SEED_PASSWORD por variable de entorno.

Flujo:
    login médico -> crear stock -> crear receta -> esperar RESERVADA
    -> login farmacéutico -> dispensar -> verificar DISPENSADA
    -> (opcional) verificar el PDF en S3 si COMPROBANTES_BUCKET está definido.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

API_BASE = (sys.argv[1] if len(sys.argv) > 1 else os.getenv("API_BASE", "http://localhost:8080/api")).rstrip("/")
PASSWORD = os.getenv("SEED_PASSWORD", "secret123-dev")
SUCURSAL = os.getenv("E2E_SUCURSAL", "Santiago Centro")
MEDICAMENTO = os.getenv("E2E_MEDICAMENTO", "Ibuprofeno 400mg")


def http(method, path, body=None, token=None):
    data = None
    headers = {"Accept": "application/json"}
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"

    request = urllib.request.Request(API_BASE + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            raw = response.read().decode("utf-8")
            return response.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as error:
        raw = error.read().decode("utf-8")
        try:
            payload = json.loads(raw)
        except json.JSONDecodeError:
            payload = raw
        raise RuntimeError(f"{method} {path} -> HTTP {error.code}: {payload}") from error


def login(username):
    status, body = http("POST", "/auth/login", {"username": username, "password": PASSWORD})
    if status != 200 or not body or "token" not in body:
        raise RuntimeError(f"Login de {username} no devolvió token: {status} {body}")
    print(f"  login {username}: OK ({body.get('role')})")
    return body["token"]


def esperar_estado(receta_id, token, esperado, timeout=90):
    inicio = time.time()
    ultimo = None
    while time.time() - inicio < timeout:
        _, receta = http("GET", f"/recetas/{receta_id}", token=token)
        ultimo = receta.get("estado")
        if ultimo == esperado:
            print(f"  receta {receta_id}: {ultimo} (OK)")
            return receta
        print(f"  receta {receta_id}: {ultimo} (esperando {esperado})")
        time.sleep(5)
    raise RuntimeError(f"Timeout esperando {esperado} para receta {receta_id}; último estado: {ultimo}")


def main():
    print(f"E2E contra {API_BASE}")
    print("1) Login médico")
    token_medico = login("medico1")

    print("2) Crear/actualizar stock")
    status, stock = http("POST", "/inventario", {
        "nombreMedicamento": MEDICAMENTO,
        "sucursal": SUCURSAL,
        "cantidadDisponible": 999,
    }, token=token_medico)
    print(f"  stock: HTTP {status} id={stock.get('id') if stock else '?'}")

    print("3) Crear receta")
    paciente = f"Paciente E2E {datetime.now().strftime('%H%M%S')}"
    status, receta = http("POST", "/recetas", {
        "pacienteNombre": paciente,
        "sucursal": SUCURSAL,
        "medicamentos": [{"nombreMedicamento": MEDICAMENTO, "cantidad": 1}],
    }, token=token_medico)
    receta_id = receta["id"]
    print(f"  receta creada: id={receta_id}, estado={receta.get('estado')}")

    print("4) Esperar reserva de stock (SQS -> inventory-service)")
    esperar_estado(receta_id, token_medico, "RESERVADA")

    print("5) Login farmacéutico y dispensación")
    token_farma = login("farma1")
    status, dispensacion = http("POST", "/dispensaciones", {"recetaId": receta_id}, token=token_farma)
    print(f"  dispensación: HTTP {status} id={dispensacion.get('id') if dispensacion else '?'}")

    print("6) Verificar estado final")
    esperar_estado(receta_id, token_farma, "DISPENSADA")

    print("7) Verificar comprobante PDF en S3 (opcional)")
    bucket = os.getenv("COMPROBANTES_BUCKET")
    if bucket:
        import subprocess
        key = f"comprobantes/{receta_id}-{dispensacion['id']}.pdf"
        try:
            result = subprocess.run(
                ["aws", "s3api", "head-object", "--bucket", bucket, "--key", key],
                capture_output=True, text=True,
            )
        except FileNotFoundError:
            print("  AVISO: AWS CLI no está en PATH; no se puede verificar el PDF.")
        else:
            if result.returncode == 0:
                print(f"  PDF encontrado: s3://{bucket}/{key}")
            else:
                print(f"  AVISO: aún no aparece s3://{bucket}/{key} (la Lambda puede tardar unos segundos)")
                print(result.stderr.strip())
    else:
        print("  COMPROBANTES_BUCKET no definido; revisar en la consola S3/CloudWatch.")

    print("\nE2E OK: login -> stock -> receta -> reserva -> dispensación -> DISPENSADA")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # noqa: BLE001 - script de prueba, mensaje claro
        print(f"\nE2E FALLÓ: {error}", file=sys.stderr)
        sys.exit(1)
