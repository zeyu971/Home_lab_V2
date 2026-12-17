## Installé OpenTofu
```
curl --proto '=https' --tlsv1.2 -fsSL https://get.opentofu.org/install-opentofu.sh -o install-opentofu.sh  
chmod +x install-opentofu.sh  
./install-opentofu.sh --install-method deb  
rm install-opentofu.sh  
tofu version  
```

## Application
```
tofu init      # télécharge le provider  
tofu plan      # montre ce qui va changer  
tofu apply     # applique (tapez "yes")  
tofu destroy   # supprime tout  
```