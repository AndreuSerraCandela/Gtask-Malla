codeunit 7001185 "Rellenar Completed DateTime"
{
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Gtask: Codeunit GTask;
        Tareas: Record "User Task";
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeTag()) then
            exit;

        Tareas.SetRange(Estado, Tareas.Estado::Finalizado);
        Tareas.SetRange("Completed DateTime", 0DT);
        if Tareas.FindSet(true) then
            repeat
                Gtask.AplicarCompletedDateTimeSiVacio(Tareas);
                if Tareas."Completed DateTime" <> 0DT then
                    Tareas.Modify(false);
            until Tareas.Next() = 0;

        UpgradeTag.SetUpgradeTag(GetUpgradeTag());
    end;

    local procedure GetUpgradeTag(): Code[250]
    begin
        exit('TASK-MALLA-COMPLETED-DT-20261125');
    end;
}