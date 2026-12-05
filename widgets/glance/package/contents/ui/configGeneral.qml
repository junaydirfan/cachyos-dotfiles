import QtQuick.Controls as QQC2
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    property alias cfg_city: city.text
    property alias cfg_zoneLabel: zoneLabel.text
    property alias cfg_zone: zone.text

    Kirigami.FormLayout {
        QQC2.TextField {
            id: city
            Kirigami.FormData.label: "Weather city:"
            placeholderText: "Toronto"
        }
        QQC2.TextField {
            id: zoneLabel
            Kirigami.FormData.label: "Second clock name:"
            placeholderText: "Pakistan"
        }
        QQC2.TextField {
            id: zone
            Kirigami.FormData.label: "Second clock time zone:"
            placeholderText: "Asia/Karachi"
        }
    }
}
