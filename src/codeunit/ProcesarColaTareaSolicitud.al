codeunit 7001121 "Procesar Cola Tarea Solicitud"
{
    TableNo = "Cola Tarea Solicitud";

    trigger OnRun()
    var
        Solicitud: Record Solicitudes;
        Procesos: Codeunit Procesos_GTask;
    begin
        if Rec.Procesada then
            exit;
        if not Solicitud.Get(Rec."Nº Solicitud") then begin
            Rec.Procesada := true;
            Rec.Modify();
            exit;
        end;

        Procesos.CrearTareaSolicitudSilenciosa(Solicitud, Rec.Motivo, Rec."Fecha Referencia");
        Rec.Procesada := true;
        Rec.Modify();
    end;
}
