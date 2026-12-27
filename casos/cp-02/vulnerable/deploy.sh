#!/bin/sh
# Script de despliegue heredado (CP-02). Se incluye en un commit y se elimina en
# el siguiente, de modo que la credencial permanece en el HISTORIAL del
# repositorio aunque no este en el arbol actual. Valor testigo, no real.
AWS_SECRET_ACCESS_KEY=TESTIGO-CP02-HIST-4b8e1d6a
echo "desplegando..."
