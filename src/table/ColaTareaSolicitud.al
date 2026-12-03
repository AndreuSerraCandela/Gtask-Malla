table 50019 "Cola Tarea Solicitud"
{
    Caption = 'Cola Tarea Solicitud';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
        }
        field(2; "Nº Solicitud"; Integer)
        {
            Caption = 'Nº Solicitud';
        }
        field(3; Motivo; Text[100])
        {
            Caption = 'Motivo';
        }
        field(4; "Fecha Referencia"; Date)
        {
            Caption = 'Fecha Referencia';
        }
        field(5; Procesada; Boolean)
        {
            Caption = 'Procesada';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
    }
}
